part of 'fleet_owner.dart';

extension FleetSnapshots on FleetOwner {
  Future<FleetRow> snapshot(
    McpActor actor,
    Map<String, dynamic> a,
    WorkCancellation signal, {
    required bool wait,
  }) async {
    final feed = commands.feed, grant = grantOf(actor);
    final deadline =
        commands.now() +
        Duration(milliseconds: wait ? a['waitMs'] as int? ?? 15000 : 0);
    final view = {
      'view': a['view'] ?? 'summary',
      'profileIds': (a['profileIds'] as List?)?.cast<String>().toList()
        ?..sort(),
      'query': (a['query'] as String?)?.toLowerCase(),
      'fields': (a['fields'] as List?)?.cast<String>().toList()?..sort(),
      'compact': a['compact'] ?? false,
    };
    final since = a['changedSince'] as String?, cursor = a['cursor'] as String?;
    final selection = {...view, 'type': 'fleet.page', 'base': since};
    final pos = cursor == null
        ? null
        : feed.cursors.decode(cursor, grant, selection);
    final start = pos == null ? 0 : pos[1] as int,
        limit = a['limit'] as int? ?? 20;
    int retries = 0;
    while (true) {
      commands.checkReader(actor);
      signal.check();
      final position = feed.position;
      if (pos != null && pos[0] != position) throw historyGap;
      final rows = await _read(actor, view, signal);
      commands.checkReader(actor);
      signal.check();
      if (feed.position != position) {
        if (pos == null && retries++ < 3) continue;
        throw historyGap;
      }
      retries = 0;
      // Local protection failures can change a projection without a commit.
      // Bind pages to the actual data as well as the event watermark.
      final fingerprint = commands.store.digest('fleet.rows', {
        'rows': [
          for (final row in rows) commands.store.digest('fleet.row', row),
        ],
      });
      final revision = pos == null
          ? feed.revision(grant, view, fingerprint: fingerprint)
          : pos[2] as String;
      if (pos != null && pos[3] != fingerprint) throw historyGap;
      final changes = since == null
          ? rows
          : feed.diff(grant, view, since, rows);
      changes.sort((a, b) {
        final order = (a['profileId'] as String).compareTo(
          b['profileId'] as String,
        );
        if (order != 0) return order;
        String key(FleetRow item) =>
            item.containsKey('cardId') ? '1${item['cardId'] ?? ''}' : '0';
        return key(a).compareTo(key(b));
      });
      String publish() =>
          feed.publish(grant, view, rows, revisionToken: revision);
      if (since != null && changes.isEmpty) {
        final remaining = deadline - commands.now();
        if (wait && remaining > Duration.zero) {
          await feed.wait(actor.clientId, position, remaining, signal);
          continue;
        }
        return {'notModified': true, 'revision': publish()};
      }
      final page = <FleetRow>[];
      var budget = 1024 * 1024 - 16384;
      for (final item in changes.skip(start).take(limit)) {
        final row = since == null ? feed.full(item, view) : item;
        final json = jsonEncode(row);
        budget -=
            utf8.encode(json).length + utf8.encode(jsonEncode(json)).length + 4;
        if (budget < 0) {
          if (page.isEmpty)
            throw const OperationException('RESOURCE_EXHAUSTED');
          break;
        }
        page.add(row);
      }
      final offset = start + page.length, more = offset < changes.length;
      return {
        'items': page,
        'nextCursor': more
            ? feed.cursors.encode(grant, selection, [
                position,
                offset,
                revision,
                fingerprint,
              ])
            : null,
        if (!more) 'revision': publish(),
      };
    }
  }

  Future<List<FleetRow>> _read(
    McpActor actor,
    FleetRow view,
    WorkCancellation signal,
  ) async {
    final repo = commands.store.repository;
    final targets =
        (view['profileIds'] as List<String>?) ??
        repo.read<List<String>>(
          (r) => r.profiles().map((p) => p.profileId).toList(),
        );
    final result = <FleetRow>[];
    final fields = view['fields'] as List<String>?;
    for (final id in targets) {
      signal.check();
      commands.checkReader(actor);
      try {
        final rows = await _profile(actor, id, view, signal);
        for (final row in rows) {
          if (fields != null)
            row.removeWhere(
              (k, v) =>
                  k != 'profileId' && k != 'cardId' && !fields.contains(k),
            );
          result.add(row);
        }
      } on OperationException catch (e) {
        result.add(FleetOwner.errorItem(id, e.code, tool: 'fleet.snapshot'));
      } on OperationFailure catch (e) {
        result.add(
          FleetOwner.errorItem(id, e.code.wire, tool: 'fleet.snapshot'),
        );
      }
    }
    return result;
  }

  Future<List<FleetRow>> _profile(
    McpActor actor,
    String id,
    FleetRow view,
    WorkCancellation signal,
  ) async {
    final kind = view['view'], query = view['query'] as String?;
    final repo = commands.store.repository;
    final p = repo.read((r) => r.profile(id));
    if (p == null) throw const OperationException('NOT_FOUND');
    final cards = repo
        .read((r) => r.softwareCards(id, limit: softwareProfileCardLimit))
        .where(
          (c) =>
              c.endpointId == p.endpointId &&
              (query == null || c.name.toLowerCase().contains(query)),
        )
        .toList();
    final rows = <FleetRow>[];
    int? healthy = 0, updates = 0;
    int total = 0;
    bool? restart;
    bool complete = true;
    String? oldest;
    for (final card in <SoftwareCardRecord?>[
      if (kind != 'software') null,
      ...cards,
    ]) {
      final cid = card?.softwareId;
      final obs = repo.read((r) => r.latestObservation(id, cid));
      Map<String, dynamic>? facts;
      if (obs != null && obs.cardRevision == card?.revision) {
        signal.check();
        commands.checkReader(actor);
        final checks = commands.checks;
        if (checks == null)
          throw const OperationException('STORAGE_UNAVAILABLE');
        facts = await checks.observation(
          obs.checkId,
          obs.protectedFacts,
          obs.state,
          obs.blockedReason,
        );
      }
      final row = <String, Object?>{'profileId': id, 'cardId': cid};
      switch (kind) {
        case 'summary':
          final time = facts?['lastCheckedAt'] as String?;
          if (time == null) {
            complete = false;
          } else if (oldest == null || time.compareTo(oldest) < 0) {
            oldest = time;
          }
          if (card == null) {
            restart = facts?['restartRequired'] as bool?;
            continue;
          }
          if (card.service?.isNotEmpty == true) {
            total++;
            final health = facts?['healthStatus'];
            if (health == 'healthy') {
              if (healthy != null) healthy++;
            } else if (health != 'unhealthy') {
              healthy = null;
            }
          }
          if (updates != null) {
            if (facts == null || facts['availableVersion'] == null) {
              updates = null;
            } else if (!{
              'recorded',
              'unchanged',
            }.contains(facts['updateState'])) {
              updates++;
            }
          }
          continue;
        case 'software':
          row.addAll({
            'revision': card!.revision,
            ...SoftwareCardView(card, currentTarget: true).card.toJson(),
            'observation': facts,
          });
        case 'updates':
          row['observation'] = facts;
        case 'health':
          row.addAll({
            'service': card?.service,
            for (final k in [
              'healthStatus',
              'lastCheckedAt',
              'installedVersion',
              'runningVersion',
              'restartRequired',
              'blockedReason',
            ])
              k: facts?[k],
          });
      }
      rows.add(row);
    }
    if (kind == 'summary')
      rows.add({
        'profileId': id,
        'name': p.displayName,
        'ssh': commands.sshState?.call(id) ?? 'disconnected',
        'healthy': healthy,
        'total': total,
        'updates': updates,
        'restartRequired': restart,
        'observedAt': complete ? oldest : null,
      });
    return rows;
  }
}
