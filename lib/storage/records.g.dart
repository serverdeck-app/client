// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'records.dart';

// **************************************************************************
// IsarCollectionGenerator
// **************************************************************************

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetAppSettingsCollection on Isar {
  IsarCollection<AppSettings> get appSettings => this.collection();
}

const AppSettingsSchema = CollectionSchema(
  name: r'AppSettings',
  id: -5633561779022347008,
  properties: {
    r'createdAt': PropertySchema(
      id: 0,
      name: r'createdAt',
      type: IsarType.long,
    ),
    r'dataRevision': PropertySchema(
      id: 1,
      name: r'dataRevision',
      type: IsarType.long,
    ),
    r'lastSuccessfulOpenAt': PropertySchema(
      id: 2,
      name: r'lastSuccessfulOpenAt',
      type: IsarType.long,
    ),
    r'logicalFormat': PropertySchema(
      id: 3,
      name: r'logicalFormat',
      type: IsarType.long,
    ),
    r'mcpEnabled': PropertySchema(
      id: 4,
      name: r'mcpEnabled',
      type: IsarType.bool,
    ),
    r'profilesListRevision': PropertySchema(
      id: 5,
      name: r'profilesListRevision',
      type: IsarType.long,
    ),
    r'settingsRevision': PropertySchema(
      id: 6,
      name: r'settingsRevision',
      type: IsarType.long,
    ),
    r'terminalConfiguration': PropertySchema(
      id: 7,
      name: r'terminalConfiguration',
      type: IsarType.string,
    ),
    r'theme': PropertySchema(id: 8, name: r'theme', type: IsarType.string),
  },

  estimateSize: _appSettingsEstimateSize,
  serialize: _appSettingsSerialize,
  deserialize: _appSettingsDeserialize,
  deserializeProp: _appSettingsDeserializeProp,
  idName: r'id',
  indexes: {},
  links: {},
  embeddedSchemas: {},

  getId: _appSettingsGetId,
  getLinks: _appSettingsGetLinks,
  attach: _appSettingsAttach,
  version: '3.4.1',
);

int _appSettingsEstimateSize(
  AppSettings object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  {
    final value = object.terminalConfiguration;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.theme.length * 3;
  return bytesCount;
}

void _appSettingsSerialize(
  AppSettings object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeLong(offsets[0], object.createdAt);
  writer.writeLong(offsets[1], object.dataRevision);
  writer.writeLong(offsets[2], object.lastSuccessfulOpenAt);
  writer.writeLong(offsets[3], object.logicalFormat);
  writer.writeBool(offsets[4], object.mcpEnabled);
  writer.writeLong(offsets[5], object.profilesListRevision);
  writer.writeLong(offsets[6], object.settingsRevision);
  writer.writeString(offsets[7], object.terminalConfiguration);
  writer.writeString(offsets[8], object.theme);
}

AppSettings _appSettingsDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = AppSettings();
  object.createdAt = reader.readLong(offsets[0]);
  object.dataRevision = reader.readLong(offsets[1]);
  object.id = id;
  object.lastSuccessfulOpenAt = reader.readLong(offsets[2]);
  object.logicalFormat = reader.readLong(offsets[3]);
  object.mcpEnabled = reader.readBool(offsets[4]);
  object.profilesListRevision = reader.readLong(offsets[5]);
  object.settingsRevision = reader.readLong(offsets[6]);
  object.terminalConfiguration = reader.readStringOrNull(offsets[7]);
  object.theme = reader.readString(offsets[8]);
  return object;
}

P _appSettingsDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readLong(offset)) as P;
    case 1:
      return (reader.readLong(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readLong(offset)) as P;
    case 4:
      return (reader.readBool(offset)) as P;
    case 5:
      return (reader.readLong(offset)) as P;
    case 6:
      return (reader.readLong(offset)) as P;
    case 7:
      return (reader.readStringOrNull(offset)) as P;
    case 8:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _appSettingsGetId(AppSettings object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _appSettingsGetLinks(AppSettings object) {
  return [];
}

void _appSettingsAttach(
  IsarCollection<dynamic> col,
  Id id,
  AppSettings object,
) {
  object.id = id;
}

extension AppSettingsQueryWhereSort
    on QueryBuilder<AppSettings, AppSettings, QWhere> {
  QueryBuilder<AppSettings, AppSettings, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension AppSettingsQueryWhere
    on QueryBuilder<AppSettings, AppSettings, QWhereClause> {
  QueryBuilder<AppSettings, AppSettings, QAfterWhereClause> idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterWhereClause> idNotEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterWhereClause> idGreaterThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension AppSettingsQueryFilter
    on QueryBuilder<AppSettings, AppSettings, QFilterCondition> {
  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  createdAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'createdAt', value: value),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  createdAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  createdAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  createdAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'createdAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  dataRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'dataRevision', value: value),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  dataRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'dataRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  dataRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'dataRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  dataRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'dataRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> idEqualTo(
    Id value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> idGreaterThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  lastSuccessfulOpenAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'lastSuccessfulOpenAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  lastSuccessfulOpenAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'lastSuccessfulOpenAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  lastSuccessfulOpenAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'lastSuccessfulOpenAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  lastSuccessfulOpenAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'lastSuccessfulOpenAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  logicalFormatEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'logicalFormat', value: value),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  logicalFormatGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'logicalFormat',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  logicalFormatLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'logicalFormat',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  logicalFormatBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'logicalFormat',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  mcpEnabledEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'mcpEnabled', value: value),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  profilesListRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'profilesListRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  profilesListRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profilesListRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  profilesListRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profilesListRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  profilesListRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profilesListRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  settingsRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'settingsRevision', value: value),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  settingsRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'settingsRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  settingsRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'settingsRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  settingsRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'settingsRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'terminalConfiguration'),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'terminalConfiguration'),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'terminalConfiguration',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'terminalConfiguration',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'terminalConfiguration',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'terminalConfiguration',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'terminalConfiguration',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'terminalConfiguration',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'terminalConfiguration',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'terminalConfiguration',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'terminalConfiguration', value: ''),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  terminalConfigurationIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          property: r'terminalConfiguration',
          value: '',
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> themeEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'theme',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  themeGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'theme',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> themeLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'theme',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> themeBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'theme',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> themeStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'theme',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> themeEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'theme',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> themeContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'theme',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> themeMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'theme',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition> themeIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'theme', value: ''),
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterFilterCondition>
  themeIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'theme', value: ''),
      );
    });
  }
}

extension AppSettingsQueryObject
    on QueryBuilder<AppSettings, AppSettings, QFilterCondition> {}

extension AppSettingsQueryLinks
    on QueryBuilder<AppSettings, AppSettings, QFilterCondition> {}

extension AppSettingsQuerySortBy
    on QueryBuilder<AppSettings, AppSettings, QSortBy> {
  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> sortByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> sortByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> sortByDataRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'dataRevision', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortByDataRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'dataRevision', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortByLastSuccessfulOpenAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSuccessfulOpenAt', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortByLastSuccessfulOpenAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSuccessfulOpenAt', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> sortByLogicalFormat() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'logicalFormat', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortByLogicalFormatDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'logicalFormat', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> sortByMcpEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mcpEnabled', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> sortByMcpEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mcpEnabled', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortByProfilesListRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profilesListRevision', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortByProfilesListRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profilesListRevision', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortBySettingsRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'settingsRevision', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortBySettingsRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'settingsRevision', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortByTerminalConfiguration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'terminalConfiguration', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  sortByTerminalConfigurationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'terminalConfiguration', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> sortByTheme() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'theme', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> sortByThemeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'theme', Sort.desc);
    });
  }
}

extension AppSettingsQuerySortThenBy
    on QueryBuilder<AppSettings, AppSettings, QSortThenBy> {
  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByDataRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'dataRevision', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenByDataRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'dataRevision', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenByLastSuccessfulOpenAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSuccessfulOpenAt', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenByLastSuccessfulOpenAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSuccessfulOpenAt', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByLogicalFormat() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'logicalFormat', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenByLogicalFormatDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'logicalFormat', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByMcpEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mcpEnabled', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByMcpEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mcpEnabled', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenByProfilesListRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profilesListRevision', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenByProfilesListRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profilesListRevision', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenBySettingsRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'settingsRevision', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenBySettingsRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'settingsRevision', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenByTerminalConfiguration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'terminalConfiguration', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy>
  thenByTerminalConfigurationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'terminalConfiguration', Sort.desc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByTheme() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'theme', Sort.asc);
    });
  }

  QueryBuilder<AppSettings, AppSettings, QAfterSortBy> thenByThemeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'theme', Sort.desc);
    });
  }
}

extension AppSettingsQueryWhereDistinct
    on QueryBuilder<AppSettings, AppSettings, QDistinct> {
  QueryBuilder<AppSettings, AppSettings, QDistinct> distinctByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'createdAt');
    });
  }

  QueryBuilder<AppSettings, AppSettings, QDistinct> distinctByDataRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'dataRevision');
    });
  }

  QueryBuilder<AppSettings, AppSettings, QDistinct>
  distinctByLastSuccessfulOpenAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'lastSuccessfulOpenAt');
    });
  }

  QueryBuilder<AppSettings, AppSettings, QDistinct> distinctByLogicalFormat() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'logicalFormat');
    });
  }

  QueryBuilder<AppSettings, AppSettings, QDistinct> distinctByMcpEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'mcpEnabled');
    });
  }

  QueryBuilder<AppSettings, AppSettings, QDistinct>
  distinctByProfilesListRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profilesListRevision');
    });
  }

  QueryBuilder<AppSettings, AppSettings, QDistinct>
  distinctBySettingsRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'settingsRevision');
    });
  }

  QueryBuilder<AppSettings, AppSettings, QDistinct>
  distinctByTerminalConfiguration({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'terminalConfiguration',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<AppSettings, AppSettings, QDistinct> distinctByTheme({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'theme', caseSensitive: caseSensitive);
    });
  }
}

extension AppSettingsQueryProperty
    on QueryBuilder<AppSettings, AppSettings, QQueryProperty> {
  QueryBuilder<AppSettings, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<AppSettings, int, QQueryOperations> createdAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'createdAt');
    });
  }

  QueryBuilder<AppSettings, int, QQueryOperations> dataRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'dataRevision');
    });
  }

  QueryBuilder<AppSettings, int, QQueryOperations>
  lastSuccessfulOpenAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'lastSuccessfulOpenAt');
    });
  }

  QueryBuilder<AppSettings, int, QQueryOperations> logicalFormatProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'logicalFormat');
    });
  }

  QueryBuilder<AppSettings, bool, QQueryOperations> mcpEnabledProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'mcpEnabled');
    });
  }

  QueryBuilder<AppSettings, int, QQueryOperations>
  profilesListRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profilesListRevision');
    });
  }

  QueryBuilder<AppSettings, int, QQueryOperations> settingsRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'settingsRevision');
    });
  }

  QueryBuilder<AppSettings, String?, QQueryOperations>
  terminalConfigurationProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'terminalConfiguration');
    });
  }

  QueryBuilder<AppSettings, String, QQueryOperations> themeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'theme');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetProfileCollection on Isar {
  IsarCollection<Profile> get profiles => this.collection();
}

const ProfileSchema = CollectionSchema(
  name: r'Profile',
  id: 1266279811925214857,
  properties: {
    r'allowClassicalSsh': PropertySchema(
      id: 0,
      name: r'allowClassicalSsh',
      type: IsarType.bool,
    ),
    r'authKind': PropertySchema(
      id: 1,
      name: r'authKind',
      type: IsarType.string,
    ),
    r'connectionRevision': PropertySchema(
      id: 2,
      name: r'connectionRevision',
      type: IsarType.long,
    ),
    r'createdAt': PropertySchema(
      id: 3,
      name: r'createdAt',
      type: IsarType.long,
    ),
    r'credentialId': PropertySchema(
      id: 4,
      name: r'credentialId',
      type: IsarType.string,
    ),
    r'displayName': PropertySchema(
      id: 5,
      name: r'displayName',
      type: IsarType.string,
    ),
    r'endpointId': PropertySchema(
      id: 6,
      name: r'endpointId',
      type: IsarType.string,
    ),
    r'normalizedHost': PropertySchema(
      id: 7,
      name: r'normalizedHost',
      type: IsarType.string,
    ),
    r'originalHost': PropertySchema(
      id: 8,
      name: r'originalHost',
      type: IsarType.string,
    ),
    r'port': PropertySchema(id: 9, name: r'port', type: IsarType.long),
    r'profileId': PropertySchema(
      id: 10,
      name: r'profileId',
      type: IsarType.string,
    ),
    r'profileRevision': PropertySchema(
      id: 11,
      name: r'profileRevision',
      type: IsarType.long,
    ),
    r'syncAutoBlocked': PropertySchema(
      id: 12,
      name: r'syncAutoBlocked',
      type: IsarType.bool,
    ),
    r'updatedAt': PropertySchema(
      id: 13,
      name: r'updatedAt',
      type: IsarType.long,
    ),
    r'username': PropertySchema(
      id: 14,
      name: r'username',
      type: IsarType.string,
    ),
  },

  estimateSize: _profileEstimateSize,
  serialize: _profileSerialize,
  deserialize: _profileDeserialize,
  deserializeProp: _profileDeserializeProp,
  idName: r'id',
  indexes: {
    r'profileId': IndexSchema(
      id: 6052971939042612300,
      name: r'profileId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'profileId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'endpointId': IndexSchema(
      id: -2131995512278992622,
      name: r'endpointId',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'endpointId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _profileGetId,
  getLinks: _profileGetLinks,
  attach: _profileAttach,
  version: '3.4.1',
);

int _profileEstimateSize(
  Profile object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.authKind.length * 3;
  bytesCount += 3 + object.credentialId.length * 3;
  bytesCount += 3 + object.displayName.length * 3;
  bytesCount += 3 + object.endpointId.length * 3;
  bytesCount += 3 + object.normalizedHost.length * 3;
  bytesCount += 3 + object.originalHost.length * 3;
  bytesCount += 3 + object.profileId.length * 3;
  bytesCount += 3 + object.username.length * 3;
  return bytesCount;
}

void _profileSerialize(
  Profile object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeBool(offsets[0], object.allowClassicalSsh);
  writer.writeString(offsets[1], object.authKind);
  writer.writeLong(offsets[2], object.connectionRevision);
  writer.writeLong(offsets[3], object.createdAt);
  writer.writeString(offsets[4], object.credentialId);
  writer.writeString(offsets[5], object.displayName);
  writer.writeString(offsets[6], object.endpointId);
  writer.writeString(offsets[7], object.normalizedHost);
  writer.writeString(offsets[8], object.originalHost);
  writer.writeLong(offsets[9], object.port);
  writer.writeString(offsets[10], object.profileId);
  writer.writeLong(offsets[11], object.profileRevision);
  writer.writeBool(offsets[12], object.syncAutoBlocked);
  writer.writeLong(offsets[13], object.updatedAt);
  writer.writeString(offsets[14], object.username);
}

Profile _profileDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = Profile();
  object.allowClassicalSsh = reader.readBool(offsets[0]);
  object.authKind = reader.readString(offsets[1]);
  object.connectionRevision = reader.readLong(offsets[2]);
  object.createdAt = reader.readLong(offsets[3]);
  object.credentialId = reader.readString(offsets[4]);
  object.displayName = reader.readString(offsets[5]);
  object.endpointId = reader.readString(offsets[6]);
  object.id = id;
  object.normalizedHost = reader.readString(offsets[7]);
  object.originalHost = reader.readString(offsets[8]);
  object.port = reader.readLong(offsets[9]);
  object.profileId = reader.readString(offsets[10]);
  object.profileRevision = reader.readLong(offsets[11]);
  object.syncAutoBlocked = reader.readBool(offsets[12]);
  object.updatedAt = reader.readLong(offsets[13]);
  object.username = reader.readString(offsets[14]);
  return object;
}

P _profileDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readBool(offset)) as P;
    case 1:
      return (reader.readString(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readLong(offset)) as P;
    case 4:
      return (reader.readString(offset)) as P;
    case 5:
      return (reader.readString(offset)) as P;
    case 6:
      return (reader.readString(offset)) as P;
    case 7:
      return (reader.readString(offset)) as P;
    case 8:
      return (reader.readString(offset)) as P;
    case 9:
      return (reader.readLong(offset)) as P;
    case 10:
      return (reader.readString(offset)) as P;
    case 11:
      return (reader.readLong(offset)) as P;
    case 12:
      return (reader.readBool(offset)) as P;
    case 13:
      return (reader.readLong(offset)) as P;
    case 14:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _profileGetId(Profile object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _profileGetLinks(Profile object) {
  return [];
}

void _profileAttach(IsarCollection<dynamic> col, Id id, Profile object) {
  object.id = id;
}

extension ProfileByIndex on IsarCollection<Profile> {
  Future<Profile?> getByProfileId(String profileId) {
    return getByIndex(r'profileId', [profileId]);
  }

  Profile? getByProfileIdSync(String profileId) {
    return getByIndexSync(r'profileId', [profileId]);
  }

  Future<bool> deleteByProfileId(String profileId) {
    return deleteByIndex(r'profileId', [profileId]);
  }

  bool deleteByProfileIdSync(String profileId) {
    return deleteByIndexSync(r'profileId', [profileId]);
  }

  Future<List<Profile?>> getAllByProfileId(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'profileId', values);
  }

  List<Profile?> getAllByProfileIdSync(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'profileId', values);
  }

  Future<int> deleteAllByProfileId(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'profileId', values);
  }

  int deleteAllByProfileIdSync(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'profileId', values);
  }

  Future<Id> putByProfileId(Profile object) {
    return putByIndex(r'profileId', object);
  }

  Id putByProfileIdSync(Profile object, {bool saveLinks = true}) {
    return putByIndexSync(r'profileId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByProfileId(List<Profile> objects) {
    return putAllByIndex(r'profileId', objects);
  }

  List<Id> putAllByProfileIdSync(
    List<Profile> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'profileId', objects, saveLinks: saveLinks);
  }
}

extension ProfileQueryWhereSort on QueryBuilder<Profile, Profile, QWhere> {
  QueryBuilder<Profile, Profile, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension ProfileQueryWhere on QueryBuilder<Profile, Profile, QWhereClause> {
  QueryBuilder<Profile, Profile, QAfterWhereClause> idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<Profile, Profile, QAfterWhereClause> idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<Profile, Profile, QAfterWhereClause> idGreaterThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterWhereClause> profileIdEqualTo(
    String profileId,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'profileId', value: [profileId]),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterWhereClause> profileIdNotEqualTo(
    String profileId,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<Profile, Profile, QAfterWhereClause> endpointIdEqualTo(
    String endpointId,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'endpointId', value: [endpointId]),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterWhereClause> endpointIdNotEqualTo(
    String endpointId,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'endpointId',
                lower: [],
                upper: [endpointId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'endpointId',
                lower: [endpointId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'endpointId',
                lower: [endpointId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'endpointId',
                lower: [],
                upper: [endpointId],
                includeUpper: false,
              ),
            );
      }
    });
  }
}

extension ProfileQueryFilter
    on QueryBuilder<Profile, Profile, QFilterCondition> {
  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  allowClassicalSshEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'allowClassicalSsh', value: value),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'authKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'authKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'authKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'authKind',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'authKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'authKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'authKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'authKind',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'authKind', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> authKindIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'authKind', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  connectionRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'connectionRevision', value: value),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  connectionRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'connectionRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  connectionRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'connectionRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  connectionRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'connectionRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> createdAtEqualTo(
    int value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'createdAt', value: value),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> createdAtGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> createdAtLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> createdAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'createdAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'credentialId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'credentialId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> credentialIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'credentialId', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  credentialIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'credentialId', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'displayName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'displayName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'displayName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'displayName',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'displayName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'displayName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'displayName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'displayName',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> displayNameIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'displayName', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  displayNameIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'displayName', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'endpointId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'endpointId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'endpointId', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> endpointIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'endpointId', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> idGreaterThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> normalizedHostEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  normalizedHostGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> normalizedHostLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> normalizedHostBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'normalizedHost',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  normalizedHostStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> normalizedHostEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> normalizedHostContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> normalizedHostMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'normalizedHost',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  normalizedHostIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'normalizedHost', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  normalizedHostIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'normalizedHost', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'originalHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'originalHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'originalHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'originalHost',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'originalHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'originalHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'originalHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'originalHost',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> originalHostIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'originalHost', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  originalHostIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'originalHost', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> portEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'port', value: value),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> portGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'port',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> portLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'port',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> portBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'port',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profileId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'profileId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileRevisionEqualTo(
    int value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'profileRevision', value: value),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition>
  profileRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profileRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileRevisionLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profileRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> profileRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profileRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> syncAutoBlockedEqualTo(
    bool value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'syncAutoBlocked', value: value),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> updatedAtEqualTo(
    int value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'updatedAt', value: value),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> updatedAtGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'updatedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> updatedAtLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'updatedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> updatedAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'updatedAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'username',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'username',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'username', value: ''),
      );
    });
  }

  QueryBuilder<Profile, Profile, QAfterFilterCondition> usernameIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'username', value: ''),
      );
    });
  }
}

extension ProfileQueryObject
    on QueryBuilder<Profile, Profile, QFilterCondition> {}

extension ProfileQueryLinks
    on QueryBuilder<Profile, Profile, QFilterCondition> {}

extension ProfileQuerySortBy on QueryBuilder<Profile, Profile, QSortBy> {
  QueryBuilder<Profile, Profile, QAfterSortBy> sortByAllowClassicalSsh() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'allowClassicalSsh', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByAllowClassicalSshDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'allowClassicalSsh', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByAuthKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authKind', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByAuthKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authKind', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByConnectionRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByCredentialId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'credentialId', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByCredentialIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'credentialId', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByDisplayName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'displayName', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByDisplayNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'displayName', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByEndpointId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByEndpointIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByNormalizedHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'normalizedHost', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByNormalizedHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'normalizedHost', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByOriginalHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'originalHost', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByOriginalHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'originalHost', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByPortDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByProfileRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileRevision', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByProfileRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileRevision', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortBySyncAutoBlocked() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncAutoBlocked', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortBySyncAutoBlockedDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncAutoBlocked', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByUpdatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAt', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByUpdatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAt', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByUsername() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> sortByUsernameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.desc);
    });
  }
}

extension ProfileQuerySortThenBy
    on QueryBuilder<Profile, Profile, QSortThenBy> {
  QueryBuilder<Profile, Profile, QAfterSortBy> thenByAllowClassicalSsh() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'allowClassicalSsh', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByAllowClassicalSshDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'allowClassicalSsh', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByAuthKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authKind', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByAuthKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authKind', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByConnectionRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByCredentialId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'credentialId', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByCredentialIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'credentialId', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByDisplayName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'displayName', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByDisplayNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'displayName', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByEndpointId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByEndpointIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByNormalizedHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'normalizedHost', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByNormalizedHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'normalizedHost', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByOriginalHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'originalHost', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByOriginalHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'originalHost', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByPortDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByProfileRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileRevision', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByProfileRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileRevision', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenBySyncAutoBlocked() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncAutoBlocked', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenBySyncAutoBlockedDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncAutoBlocked', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByUpdatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAt', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByUpdatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAt', Sort.desc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByUsername() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.asc);
    });
  }

  QueryBuilder<Profile, Profile, QAfterSortBy> thenByUsernameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.desc);
    });
  }
}

extension ProfileQueryWhereDistinct
    on QueryBuilder<Profile, Profile, QDistinct> {
  QueryBuilder<Profile, Profile, QDistinct> distinctByAllowClassicalSsh() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'allowClassicalSsh');
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByAuthKind({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'authKind', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'connectionRevision');
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'createdAt');
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByCredentialId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'credentialId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByDisplayName({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'displayName', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByEndpointId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'endpointId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByNormalizedHost({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'normalizedHost',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByOriginalHost({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'originalHost', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'port');
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByProfileId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profileId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByProfileRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profileRevision');
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctBySyncAutoBlocked() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'syncAutoBlocked');
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByUpdatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'updatedAt');
    });
  }

  QueryBuilder<Profile, Profile, QDistinct> distinctByUsername({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'username', caseSensitive: caseSensitive);
    });
  }
}

extension ProfileQueryProperty
    on QueryBuilder<Profile, Profile, QQueryProperty> {
  QueryBuilder<Profile, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<Profile, bool, QQueryOperations> allowClassicalSshProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'allowClassicalSsh');
    });
  }

  QueryBuilder<Profile, String, QQueryOperations> authKindProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'authKind');
    });
  }

  QueryBuilder<Profile, int, QQueryOperations> connectionRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'connectionRevision');
    });
  }

  QueryBuilder<Profile, int, QQueryOperations> createdAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'createdAt');
    });
  }

  QueryBuilder<Profile, String, QQueryOperations> credentialIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'credentialId');
    });
  }

  QueryBuilder<Profile, String, QQueryOperations> displayNameProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'displayName');
    });
  }

  QueryBuilder<Profile, String, QQueryOperations> endpointIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'endpointId');
    });
  }

  QueryBuilder<Profile, String, QQueryOperations> normalizedHostProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'normalizedHost');
    });
  }

  QueryBuilder<Profile, String, QQueryOperations> originalHostProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'originalHost');
    });
  }

  QueryBuilder<Profile, int, QQueryOperations> portProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'port');
    });
  }

  QueryBuilder<Profile, String, QQueryOperations> profileIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profileId');
    });
  }

  QueryBuilder<Profile, int, QQueryOperations> profileRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profileRevision');
    });
  }

  QueryBuilder<Profile, bool, QQueryOperations> syncAutoBlockedProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'syncAutoBlocked');
    });
  }

  QueryBuilder<Profile, int, QQueryOperations> updatedAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'updatedAt');
    });
  }

  QueryBuilder<Profile, String, QQueryOperations> usernameProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'username');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetCredentialCollection on Isar {
  IsarCollection<Credential> get credentials => this.collection();
}

const CredentialSchema = CollectionSchema(
  name: r'Credential',
  id: 8105671720389824406,
  properties: {
    r'credentialId': PropertySchema(
      id: 0,
      name: r'credentialId',
      type: IsarType.string,
    ),
    r'kind': PropertySchema(id: 1, name: r'kind', type: IsarType.string),
    r'profileId': PropertySchema(
      id: 2,
      name: r'profileId',
      type: IsarType.string,
    ),
    r'protectedBytes': PropertySchema(
      id: 3,
      name: r'protectedBytes',
      type: IsarType.byteList,
    ),
    r'publicKeyBits': PropertySchema(
      id: 4,
      name: r'publicKeyBits',
      type: IsarType.long,
    ),
    r'publicKeyBytes': PropertySchema(
      id: 5,
      name: r'publicKeyBytes',
      type: IsarType.byteList,
    ),
    r'publicKeyType': PropertySchema(
      id: 6,
      name: r'publicKeyType',
      type: IsarType.string,
    ),
    r'secretRevision': PropertySchema(
      id: 7,
      name: r'secretRevision',
      type: IsarType.long,
    ),
  },

  estimateSize: _credentialEstimateSize,
  serialize: _credentialSerialize,
  deserialize: _credentialDeserialize,
  deserializeProp: _credentialDeserializeProp,
  idName: r'id',
  indexes: {
    r'credentialId': IndexSchema(
      id: 7147664887779844858,
      name: r'credentialId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'credentialId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'profileId': IndexSchema(
      id: 6052971939042612300,
      name: r'profileId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'profileId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _credentialGetId,
  getLinks: _credentialGetLinks,
  attach: _credentialAttach,
  version: '3.4.1',
);

int _credentialEstimateSize(
  Credential object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.credentialId.length * 3;
  bytesCount += 3 + object.kind.length * 3;
  bytesCount += 3 + object.profileId.length * 3;
  bytesCount += 3 + object.protectedBytes.length;
  {
    final value = object.publicKeyBytes;
    if (value != null) {
      bytesCount += 3 + value.length;
    }
  }
  {
    final value = object.publicKeyType;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  return bytesCount;
}

void _credentialSerialize(
  Credential object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.credentialId);
  writer.writeString(offsets[1], object.kind);
  writer.writeString(offsets[2], object.profileId);
  writer.writeByteList(offsets[3], object.protectedBytes);
  writer.writeLong(offsets[4], object.publicKeyBits);
  writer.writeByteList(offsets[5], object.publicKeyBytes);
  writer.writeString(offsets[6], object.publicKeyType);
  writer.writeLong(offsets[7], object.secretRevision);
}

Credential _credentialDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = Credential();
  object.credentialId = reader.readString(offsets[0]);
  object.id = id;
  object.kind = reader.readString(offsets[1]);
  object.profileId = reader.readString(offsets[2]);
  object.protectedBytes = reader.readByteList(offsets[3]) ?? [];
  object.publicKeyBits = reader.readLongOrNull(offsets[4]);
  object.publicKeyBytes = reader.readByteList(offsets[5]);
  object.publicKeyType = reader.readStringOrNull(offsets[6]);
  object.secretRevision = reader.readLong(offsets[7]);
  return object;
}

P _credentialDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readString(offset)) as P;
    case 1:
      return (reader.readString(offset)) as P;
    case 2:
      return (reader.readString(offset)) as P;
    case 3:
      return (reader.readByteList(offset) ?? []) as P;
    case 4:
      return (reader.readLongOrNull(offset)) as P;
    case 5:
      return (reader.readByteList(offset)) as P;
    case 6:
      return (reader.readStringOrNull(offset)) as P;
    case 7:
      return (reader.readLong(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _credentialGetId(Credential object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _credentialGetLinks(Credential object) {
  return [];
}

void _credentialAttach(IsarCollection<dynamic> col, Id id, Credential object) {
  object.id = id;
}

extension CredentialByIndex on IsarCollection<Credential> {
  Future<Credential?> getByCredentialId(String credentialId) {
    return getByIndex(r'credentialId', [credentialId]);
  }

  Credential? getByCredentialIdSync(String credentialId) {
    return getByIndexSync(r'credentialId', [credentialId]);
  }

  Future<bool> deleteByCredentialId(String credentialId) {
    return deleteByIndex(r'credentialId', [credentialId]);
  }

  bool deleteByCredentialIdSync(String credentialId) {
    return deleteByIndexSync(r'credentialId', [credentialId]);
  }

  Future<List<Credential?>> getAllByCredentialId(
    List<String> credentialIdValues,
  ) {
    final values = credentialIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'credentialId', values);
  }

  List<Credential?> getAllByCredentialIdSync(List<String> credentialIdValues) {
    final values = credentialIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'credentialId', values);
  }

  Future<int> deleteAllByCredentialId(List<String> credentialIdValues) {
    final values = credentialIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'credentialId', values);
  }

  int deleteAllByCredentialIdSync(List<String> credentialIdValues) {
    final values = credentialIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'credentialId', values);
  }

  Future<Id> putByCredentialId(Credential object) {
    return putByIndex(r'credentialId', object);
  }

  Id putByCredentialIdSync(Credential object, {bool saveLinks = true}) {
    return putByIndexSync(r'credentialId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByCredentialId(List<Credential> objects) {
    return putAllByIndex(r'credentialId', objects);
  }

  List<Id> putAllByCredentialIdSync(
    List<Credential> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'credentialId', objects, saveLinks: saveLinks);
  }

  Future<Credential?> getByProfileId(String profileId) {
    return getByIndex(r'profileId', [profileId]);
  }

  Credential? getByProfileIdSync(String profileId) {
    return getByIndexSync(r'profileId', [profileId]);
  }

  Future<bool> deleteByProfileId(String profileId) {
    return deleteByIndex(r'profileId', [profileId]);
  }

  bool deleteByProfileIdSync(String profileId) {
    return deleteByIndexSync(r'profileId', [profileId]);
  }

  Future<List<Credential?>> getAllByProfileId(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'profileId', values);
  }

  List<Credential?> getAllByProfileIdSync(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'profileId', values);
  }

  Future<int> deleteAllByProfileId(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'profileId', values);
  }

  int deleteAllByProfileIdSync(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'profileId', values);
  }

  Future<Id> putByProfileId(Credential object) {
    return putByIndex(r'profileId', object);
  }

  Id putByProfileIdSync(Credential object, {bool saveLinks = true}) {
    return putByIndexSync(r'profileId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByProfileId(List<Credential> objects) {
    return putAllByIndex(r'profileId', objects);
  }

  List<Id> putAllByProfileIdSync(
    List<Credential> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'profileId', objects, saveLinks: saveLinks);
  }
}

extension CredentialQueryWhereSort
    on QueryBuilder<Credential, Credential, QWhere> {
  QueryBuilder<Credential, Credential, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension CredentialQueryWhere
    on QueryBuilder<Credential, Credential, QWhereClause> {
  QueryBuilder<Credential, Credential, QAfterWhereClause> idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<Credential, Credential, QAfterWhereClause> idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<Credential, Credential, QAfterWhereClause> idGreaterThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterWhereClause> credentialIdEqualTo(
    String credentialId,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'credentialId',
          value: [credentialId],
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterWhereClause>
  credentialIdNotEqualTo(String credentialId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'credentialId',
                lower: [],
                upper: [credentialId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'credentialId',
                lower: [credentialId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'credentialId',
                lower: [credentialId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'credentialId',
                lower: [],
                upper: [credentialId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<Credential, Credential, QAfterWhereClause> profileIdEqualTo(
    String profileId,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'profileId', value: [profileId]),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterWhereClause> profileIdNotEqualTo(
    String profileId,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            );
      }
    });
  }
}

extension CredentialQueryFilter
    on QueryBuilder<Credential, Credential, QFilterCondition> {
  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'credentialId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'credentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'credentialId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'credentialId', value: ''),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  credentialIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'credentialId', value: ''),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> idEqualTo(
    Id value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> idGreaterThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'kind',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'kind',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'kind', value: ''),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> kindIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'kind', value: ''),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> profileIdEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  profileIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> profileIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> profileIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profileId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  profileIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> profileIdEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> profileIdContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition> profileIdMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'profileId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  profileIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  profileIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'protectedBytes', value: value),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'protectedBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'protectedBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'protectedBytes',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedBytes', length, true, length, true);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedBytes', 0, true, 0, true);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedBytes', 0, false, 999999, true);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedBytes', 0, true, length, include);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedBytes', length, include, 999999, true);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  protectedBytesLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedBytes',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBitsIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'publicKeyBits'),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBitsIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'publicKeyBits'),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBitsEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'publicKeyBits', value: value),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBitsGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'publicKeyBits',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBitsLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'publicKeyBits',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBitsBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'publicKeyBits',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'publicKeyBytes'),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'publicKeyBytes'),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'publicKeyBytes', value: value),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'publicKeyBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'publicKeyBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'publicKeyBytes',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'publicKeyBytes', length, true, length, true);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'publicKeyBytes', 0, true, 0, true);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'publicKeyBytes', 0, false, 999999, true);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'publicKeyBytes', 0, true, length, include);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'publicKeyBytes', length, include, 999999, true);
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyBytesLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'publicKeyBytes',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'publicKeyType'),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'publicKeyType'),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'publicKeyType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'publicKeyType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'publicKeyType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'publicKeyType',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'publicKeyType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'publicKeyType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'publicKeyType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'publicKeyType',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'publicKeyType', value: ''),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  publicKeyTypeIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'publicKeyType', value: ''),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  secretRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'secretRevision', value: value),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  secretRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'secretRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  secretRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'secretRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<Credential, Credential, QAfterFilterCondition>
  secretRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'secretRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension CredentialQueryObject
    on QueryBuilder<Credential, Credential, QFilterCondition> {}

extension CredentialQueryLinks
    on QueryBuilder<Credential, Credential, QFilterCondition> {}

extension CredentialQuerySortBy
    on QueryBuilder<Credential, Credential, QSortBy> {
  QueryBuilder<Credential, Credential, QAfterSortBy> sortByCredentialId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'credentialId', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByCredentialIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'credentialId', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByPublicKeyBits() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'publicKeyBits', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByPublicKeyBitsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'publicKeyBits', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByPublicKeyType() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'publicKeyType', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortByPublicKeyTypeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'publicKeyType', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> sortBySecretRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'secretRevision', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy>
  sortBySecretRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'secretRevision', Sort.desc);
    });
  }
}

extension CredentialQuerySortThenBy
    on QueryBuilder<Credential, Credential, QSortThenBy> {
  QueryBuilder<Credential, Credential, QAfterSortBy> thenByCredentialId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'credentialId', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByCredentialIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'credentialId', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByPublicKeyBits() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'publicKeyBits', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByPublicKeyBitsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'publicKeyBits', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByPublicKeyType() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'publicKeyType', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenByPublicKeyTypeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'publicKeyType', Sort.desc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy> thenBySecretRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'secretRevision', Sort.asc);
    });
  }

  QueryBuilder<Credential, Credential, QAfterSortBy>
  thenBySecretRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'secretRevision', Sort.desc);
    });
  }
}

extension CredentialQueryWhereDistinct
    on QueryBuilder<Credential, Credential, QDistinct> {
  QueryBuilder<Credential, Credential, QDistinct> distinctByCredentialId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'credentialId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Credential, Credential, QDistinct> distinctByKind({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'kind', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Credential, Credential, QDistinct> distinctByProfileId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profileId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<Credential, Credential, QDistinct> distinctByProtectedBytes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'protectedBytes');
    });
  }

  QueryBuilder<Credential, Credential, QDistinct> distinctByPublicKeyBits() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'publicKeyBits');
    });
  }

  QueryBuilder<Credential, Credential, QDistinct> distinctByPublicKeyBytes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'publicKeyBytes');
    });
  }

  QueryBuilder<Credential, Credential, QDistinct> distinctByPublicKeyType({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'publicKeyType',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<Credential, Credential, QDistinct> distinctBySecretRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'secretRevision');
    });
  }
}

extension CredentialQueryProperty
    on QueryBuilder<Credential, Credential, QQueryProperty> {
  QueryBuilder<Credential, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<Credential, String, QQueryOperations> credentialIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'credentialId');
    });
  }

  QueryBuilder<Credential, String, QQueryOperations> kindProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'kind');
    });
  }

  QueryBuilder<Credential, String, QQueryOperations> profileIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profileId');
    });
  }

  QueryBuilder<Credential, List<int>, QQueryOperations>
  protectedBytesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'protectedBytes');
    });
  }

  QueryBuilder<Credential, int?, QQueryOperations> publicKeyBitsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'publicKeyBits');
    });
  }

  QueryBuilder<Credential, List<int>?, QQueryOperations>
  publicKeyBytesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'publicKeyBytes');
    });
  }

  QueryBuilder<Credential, String?, QQueryOperations> publicKeyTypeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'publicKeyType');
    });
  }

  QueryBuilder<Credential, int, QQueryOperations> secretRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'secretRevision');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetEndpointTrustCollection on Isar {
  IsarCollection<EndpointTrust> get endpointTrusts => this.collection();
}

const EndpointTrustSchema = CollectionSchema(
  name: r'EndpointTrust',
  id: 7962811943592738028,
  properties: {
    r'acceptedAt': PropertySchema(
      id: 0,
      name: r'acceptedAt',
      type: IsarType.long,
    ),
    r'acceptedFingerprint': PropertySchema(
      id: 1,
      name: r'acceptedFingerprint',
      type: IsarType.string,
    ),
    r'acceptedKeyBytes': PropertySchema(
      id: 2,
      name: r'acceptedKeyBytes',
      type: IsarType.byteList,
    ),
    r'acceptedType': PropertySchema(
      id: 3,
      name: r'acceptedType',
      type: IsarType.string,
    ),
    r'changed': PropertySchema(id: 4, name: r'changed', type: IsarType.bool),
    r'detectedAt': PropertySchema(
      id: 5,
      name: r'detectedAt',
      type: IsarType.long,
    ),
    r'endpointId': PropertySchema(
      id: 6,
      name: r'endpointId',
      type: IsarType.string,
    ),
    r'lastSeenAt': PropertySchema(
      id: 7,
      name: r'lastSeenAt',
      type: IsarType.long,
    ),
    r'normalizedHost': PropertySchema(
      id: 8,
      name: r'normalizedHost',
      type: IsarType.string,
    ),
    r'observationRevision': PropertySchema(
      id: 9,
      name: r'observationRevision',
      type: IsarType.long,
    ),
    r'observedFingerprint': PropertySchema(
      id: 10,
      name: r'observedFingerprint',
      type: IsarType.string,
    ),
    r'observedKeyBytes': PropertySchema(
      id: 11,
      name: r'observedKeyBytes',
      type: IsarType.byteList,
    ),
    r'observedType': PropertySchema(
      id: 12,
      name: r'observedType',
      type: IsarType.string,
    ),
    r'port': PropertySchema(id: 13, name: r'port', type: IsarType.long),
    r'profileRefCount': PropertySchema(
      id: 14,
      name: r'profileRefCount',
      type: IsarType.long,
    ),
    r'trustRevision': PropertySchema(
      id: 15,
      name: r'trustRevision',
      type: IsarType.long,
    ),
  },

  estimateSize: _endpointTrustEstimateSize,
  serialize: _endpointTrustSerialize,
  deserialize: _endpointTrustDeserialize,
  deserializeProp: _endpointTrustDeserializeProp,
  idName: r'id',
  indexes: {
    r'endpointId': IndexSchema(
      id: -2131995512278992622,
      name: r'endpointId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'endpointId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'normalizedHost_port': IndexSchema(
      id: 5518626834945125780,
      name: r'normalizedHost_port',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'normalizedHost',
          type: IndexType.hash,
          caseSensitive: true,
        ),
        IndexPropertySchema(
          name: r'port',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _endpointTrustGetId,
  getLinks: _endpointTrustGetLinks,
  attach: _endpointTrustAttach,
  version: '3.4.1',
);

int _endpointTrustEstimateSize(
  EndpointTrust object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  {
    final value = object.acceptedFingerprint;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.acceptedKeyBytes;
    if (value != null) {
      bytesCount += 3 + value.length;
    }
  }
  {
    final value = object.acceptedType;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.endpointId.length * 3;
  bytesCount += 3 + object.normalizedHost.length * 3;
  {
    final value = object.observedFingerprint;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.observedKeyBytes;
    if (value != null) {
      bytesCount += 3 + value.length;
    }
  }
  {
    final value = object.observedType;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  return bytesCount;
}

void _endpointTrustSerialize(
  EndpointTrust object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeLong(offsets[0], object.acceptedAt);
  writer.writeString(offsets[1], object.acceptedFingerprint);
  writer.writeByteList(offsets[2], object.acceptedKeyBytes);
  writer.writeString(offsets[3], object.acceptedType);
  writer.writeBool(offsets[4], object.changed);
  writer.writeLong(offsets[5], object.detectedAt);
  writer.writeString(offsets[6], object.endpointId);
  writer.writeLong(offsets[7], object.lastSeenAt);
  writer.writeString(offsets[8], object.normalizedHost);
  writer.writeLong(offsets[9], object.observationRevision);
  writer.writeString(offsets[10], object.observedFingerprint);
  writer.writeByteList(offsets[11], object.observedKeyBytes);
  writer.writeString(offsets[12], object.observedType);
  writer.writeLong(offsets[13], object.port);
  writer.writeLong(offsets[14], object.profileRefCount);
  writer.writeLong(offsets[15], object.trustRevision);
}

EndpointTrust _endpointTrustDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = EndpointTrust();
  object.acceptedAt = reader.readLongOrNull(offsets[0]);
  object.acceptedFingerprint = reader.readStringOrNull(offsets[1]);
  object.acceptedKeyBytes = reader.readByteList(offsets[2]);
  object.acceptedType = reader.readStringOrNull(offsets[3]);
  object.changed = reader.readBool(offsets[4]);
  object.detectedAt = reader.readLongOrNull(offsets[5]);
  object.endpointId = reader.readString(offsets[6]);
  object.id = id;
  object.lastSeenAt = reader.readLongOrNull(offsets[7]);
  object.normalizedHost = reader.readString(offsets[8]);
  object.observationRevision = reader.readLong(offsets[9]);
  object.observedFingerprint = reader.readStringOrNull(offsets[10]);
  object.observedKeyBytes = reader.readByteList(offsets[11]);
  object.observedType = reader.readStringOrNull(offsets[12]);
  object.port = reader.readLong(offsets[13]);
  object.profileRefCount = reader.readLong(offsets[14]);
  object.trustRevision = reader.readLong(offsets[15]);
  return object;
}

P _endpointTrustDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readLongOrNull(offset)) as P;
    case 1:
      return (reader.readStringOrNull(offset)) as P;
    case 2:
      return (reader.readByteList(offset)) as P;
    case 3:
      return (reader.readStringOrNull(offset)) as P;
    case 4:
      return (reader.readBool(offset)) as P;
    case 5:
      return (reader.readLongOrNull(offset)) as P;
    case 6:
      return (reader.readString(offset)) as P;
    case 7:
      return (reader.readLongOrNull(offset)) as P;
    case 8:
      return (reader.readString(offset)) as P;
    case 9:
      return (reader.readLong(offset)) as P;
    case 10:
      return (reader.readStringOrNull(offset)) as P;
    case 11:
      return (reader.readByteList(offset)) as P;
    case 12:
      return (reader.readStringOrNull(offset)) as P;
    case 13:
      return (reader.readLong(offset)) as P;
    case 14:
      return (reader.readLong(offset)) as P;
    case 15:
      return (reader.readLong(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _endpointTrustGetId(EndpointTrust object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _endpointTrustGetLinks(EndpointTrust object) {
  return [];
}

void _endpointTrustAttach(
  IsarCollection<dynamic> col,
  Id id,
  EndpointTrust object,
) {
  object.id = id;
}

extension EndpointTrustByIndex on IsarCollection<EndpointTrust> {
  Future<EndpointTrust?> getByEndpointId(String endpointId) {
    return getByIndex(r'endpointId', [endpointId]);
  }

  EndpointTrust? getByEndpointIdSync(String endpointId) {
    return getByIndexSync(r'endpointId', [endpointId]);
  }

  Future<bool> deleteByEndpointId(String endpointId) {
    return deleteByIndex(r'endpointId', [endpointId]);
  }

  bool deleteByEndpointIdSync(String endpointId) {
    return deleteByIndexSync(r'endpointId', [endpointId]);
  }

  Future<List<EndpointTrust?>> getAllByEndpointId(
    List<String> endpointIdValues,
  ) {
    final values = endpointIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'endpointId', values);
  }

  List<EndpointTrust?> getAllByEndpointIdSync(List<String> endpointIdValues) {
    final values = endpointIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'endpointId', values);
  }

  Future<int> deleteAllByEndpointId(List<String> endpointIdValues) {
    final values = endpointIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'endpointId', values);
  }

  int deleteAllByEndpointIdSync(List<String> endpointIdValues) {
    final values = endpointIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'endpointId', values);
  }

  Future<Id> putByEndpointId(EndpointTrust object) {
    return putByIndex(r'endpointId', object);
  }

  Id putByEndpointIdSync(EndpointTrust object, {bool saveLinks = true}) {
    return putByIndexSync(r'endpointId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByEndpointId(List<EndpointTrust> objects) {
    return putAllByIndex(r'endpointId', objects);
  }

  List<Id> putAllByEndpointIdSync(
    List<EndpointTrust> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'endpointId', objects, saveLinks: saveLinks);
  }

  Future<EndpointTrust?> getByNormalizedHostPort(
    String normalizedHost,
    int port,
  ) {
    return getByIndex(r'normalizedHost_port', [normalizedHost, port]);
  }

  EndpointTrust? getByNormalizedHostPortSync(String normalizedHost, int port) {
    return getByIndexSync(r'normalizedHost_port', [normalizedHost, port]);
  }

  Future<bool> deleteByNormalizedHostPort(String normalizedHost, int port) {
    return deleteByIndex(r'normalizedHost_port', [normalizedHost, port]);
  }

  bool deleteByNormalizedHostPortSync(String normalizedHost, int port) {
    return deleteByIndexSync(r'normalizedHost_port', [normalizedHost, port]);
  }

  Future<List<EndpointTrust?>> getAllByNormalizedHostPort(
    List<String> normalizedHostValues,
    List<int> portValues,
  ) {
    final len = normalizedHostValues.length;
    assert(
      portValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([normalizedHostValues[i], portValues[i]]);
    }

    return getAllByIndex(r'normalizedHost_port', values);
  }

  List<EndpointTrust?> getAllByNormalizedHostPortSync(
    List<String> normalizedHostValues,
    List<int> portValues,
  ) {
    final len = normalizedHostValues.length;
    assert(
      portValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([normalizedHostValues[i], portValues[i]]);
    }

    return getAllByIndexSync(r'normalizedHost_port', values);
  }

  Future<int> deleteAllByNormalizedHostPort(
    List<String> normalizedHostValues,
    List<int> portValues,
  ) {
    final len = normalizedHostValues.length;
    assert(
      portValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([normalizedHostValues[i], portValues[i]]);
    }

    return deleteAllByIndex(r'normalizedHost_port', values);
  }

  int deleteAllByNormalizedHostPortSync(
    List<String> normalizedHostValues,
    List<int> portValues,
  ) {
    final len = normalizedHostValues.length;
    assert(
      portValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([normalizedHostValues[i], portValues[i]]);
    }

    return deleteAllByIndexSync(r'normalizedHost_port', values);
  }

  Future<Id> putByNormalizedHostPort(EndpointTrust object) {
    return putByIndex(r'normalizedHost_port', object);
  }

  Id putByNormalizedHostPortSync(
    EndpointTrust object, {
    bool saveLinks = true,
  }) {
    return putByIndexSync(r'normalizedHost_port', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByNormalizedHostPort(List<EndpointTrust> objects) {
    return putAllByIndex(r'normalizedHost_port', objects);
  }

  List<Id> putAllByNormalizedHostPortSync(
    List<EndpointTrust> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(
      r'normalizedHost_port',
      objects,
      saveLinks: saveLinks,
    );
  }
}

extension EndpointTrustQueryWhereSort
    on QueryBuilder<EndpointTrust, EndpointTrust, QWhere> {
  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension EndpointTrustQueryWhere
    on QueryBuilder<EndpointTrust, EndpointTrust, QWhereClause> {
  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause> idEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause> idNotEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause> idGreaterThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  endpointIdEqualTo(String endpointId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'endpointId', value: [endpointId]),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  endpointIdNotEqualTo(String endpointId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'endpointId',
                lower: [],
                upper: [endpointId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'endpointId',
                lower: [endpointId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'endpointId',
                lower: [endpointId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'endpointId',
                lower: [],
                upper: [endpointId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  normalizedHostEqualToAnyPort(String normalizedHost) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'normalizedHost_port',
          value: [normalizedHost],
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  normalizedHostNotEqualToAnyPort(String normalizedHost) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'normalizedHost_port',
                lower: [],
                upper: [normalizedHost],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'normalizedHost_port',
                lower: [normalizedHost],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'normalizedHost_port',
                lower: [normalizedHost],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'normalizedHost_port',
                lower: [],
                upper: [normalizedHost],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  normalizedHostPortEqualTo(String normalizedHost, int port) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'normalizedHost_port',
          value: [normalizedHost, port],
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  normalizedHostEqualToPortNotEqualTo(String normalizedHost, int port) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'normalizedHost_port',
                lower: [normalizedHost],
                upper: [normalizedHost, port],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'normalizedHost_port',
                lower: [normalizedHost, port],
                includeLower: false,
                upper: [normalizedHost],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'normalizedHost_port',
                lower: [normalizedHost, port],
                includeLower: false,
                upper: [normalizedHost],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'normalizedHost_port',
                lower: [normalizedHost],
                upper: [normalizedHost, port],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  normalizedHostEqualToPortGreaterThan(
    String normalizedHost,
    int port, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'normalizedHost_port',
          lower: [normalizedHost, port],
          includeLower: include,
          upper: [normalizedHost],
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  normalizedHostEqualToPortLessThan(
    String normalizedHost,
    int port, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'normalizedHost_port',
          lower: [normalizedHost],
          upper: [normalizedHost, port],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterWhereClause>
  normalizedHostEqualToPortBetween(
    String normalizedHost,
    int lowerPort,
    int upperPort, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'normalizedHost_port',
          lower: [normalizedHost, lowerPort],
          includeLower: includeLower,
          upper: [normalizedHost, upperPort],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension EndpointTrustQueryFilter
    on QueryBuilder<EndpointTrust, EndpointTrust, QFilterCondition> {
  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedAtIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'acceptedAt'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedAtIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'acceptedAt'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedAtEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'acceptedAt', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedAtGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'acceptedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedAtLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'acceptedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedAtBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'acceptedAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'acceptedFingerprint'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'acceptedFingerprint'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'acceptedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'acceptedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'acceptedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'acceptedFingerprint',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'acceptedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'acceptedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'acceptedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'acceptedFingerprint',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'acceptedFingerprint', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedFingerprintIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          property: r'acceptedFingerprint',
          value: '',
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'acceptedKeyBytes'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'acceptedKeyBytes'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'acceptedKeyBytes', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'acceptedKeyBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'acceptedKeyBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'acceptedKeyBytes',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'acceptedKeyBytes', length, true, length, true);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'acceptedKeyBytes', 0, true, 0, true);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'acceptedKeyBytes', 0, false, 999999, true);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'acceptedKeyBytes', 0, true, length, include);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'acceptedKeyBytes',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedKeyBytesLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'acceptedKeyBytes',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'acceptedType'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'acceptedType'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'acceptedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'acceptedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'acceptedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'acceptedType',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'acceptedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'acceptedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'acceptedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'acceptedType',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'acceptedType', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  acceptedTypeIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'acceptedType', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  changedEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'changed', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  detectedAtIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'detectedAt'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  detectedAtIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'detectedAt'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  detectedAtEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'detectedAt', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  detectedAtGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'detectedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  detectedAtLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'detectedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  detectedAtBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'detectedAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'endpointId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'endpointId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'endpointId', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  endpointIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'endpointId', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition> idEqualTo(
    Id value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition> idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  lastSeenAtIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'lastSeenAt'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  lastSeenAtIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'lastSeenAt'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  lastSeenAtEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'lastSeenAt', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  lastSeenAtGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'lastSeenAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  lastSeenAtLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'lastSeenAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  lastSeenAtBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'lastSeenAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'normalizedHost',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'normalizedHost',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'normalizedHost',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'normalizedHost', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  normalizedHostIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'normalizedHost', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observationRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'observationRevision', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observationRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'observationRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observationRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'observationRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observationRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'observationRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'observedFingerprint'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'observedFingerprint'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'observedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'observedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'observedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'observedFingerprint',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'observedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'observedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'observedFingerprint',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'observedFingerprint',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'observedFingerprint', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedFingerprintIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          property: r'observedFingerprint',
          value: '',
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'observedKeyBytes'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'observedKeyBytes'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'observedKeyBytes', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'observedKeyBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'observedKeyBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'observedKeyBytes',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'observedKeyBytes', length, true, length, true);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'observedKeyBytes', 0, true, 0, true);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'observedKeyBytes', 0, false, 999999, true);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'observedKeyBytes', 0, true, length, include);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'observedKeyBytes',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedKeyBytesLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'observedKeyBytes',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'observedType'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'observedType'),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'observedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'observedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'observedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'observedType',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'observedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'observedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'observedType',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'observedType',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'observedType', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  observedTypeIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'observedType', value: ''),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition> portEqualTo(
    int value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'port', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  portGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'port',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  portLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'port',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition> portBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'port',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  profileRefCountEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'profileRefCount', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  profileRefCountGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profileRefCount',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  profileRefCountLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profileRefCount',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  profileRefCountBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profileRefCount',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  trustRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'trustRevision', value: value),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  trustRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'trustRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  trustRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'trustRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterFilterCondition>
  trustRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'trustRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension EndpointTrustQueryObject
    on QueryBuilder<EndpointTrust, EndpointTrust, QFilterCondition> {}

extension EndpointTrustQueryLinks
    on QueryBuilder<EndpointTrust, EndpointTrust, QFilterCondition> {}

extension EndpointTrustQuerySortBy
    on QueryBuilder<EndpointTrust, EndpointTrust, QSortBy> {
  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> sortByAcceptedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedAt', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByAcceptedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedAt', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByAcceptedFingerprint() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedFingerprint', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByAcceptedFingerprintDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedFingerprint', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByAcceptedType() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedType', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByAcceptedTypeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedType', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> sortByChanged() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'changed', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> sortByChangedDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'changed', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> sortByDetectedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'detectedAt', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByDetectedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'detectedAt', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> sortByEndpointId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByEndpointIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> sortByLastSeenAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSeenAt', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByLastSeenAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSeenAt', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByNormalizedHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'normalizedHost', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByNormalizedHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'normalizedHost', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByObservationRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observationRevision', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByObservationRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observationRevision', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByObservedFingerprint() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observedFingerprint', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByObservedFingerprintDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observedFingerprint', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByObservedType() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observedType', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByObservedTypeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observedType', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> sortByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> sortByPortDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByProfileRefCount() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileRefCount', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByProfileRefCountDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileRefCount', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByTrustRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'trustRevision', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  sortByTrustRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'trustRevision', Sort.desc);
    });
  }
}

extension EndpointTrustQuerySortThenBy
    on QueryBuilder<EndpointTrust, EndpointTrust, QSortThenBy> {
  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByAcceptedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedAt', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByAcceptedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedAt', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByAcceptedFingerprint() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedFingerprint', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByAcceptedFingerprintDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedFingerprint', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByAcceptedType() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedType', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByAcceptedTypeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'acceptedType', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByChanged() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'changed', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByChangedDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'changed', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByDetectedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'detectedAt', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByDetectedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'detectedAt', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByEndpointId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByEndpointIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByLastSeenAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSeenAt', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByLastSeenAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSeenAt', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByNormalizedHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'normalizedHost', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByNormalizedHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'normalizedHost', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByObservationRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observationRevision', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByObservationRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observationRevision', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByObservedFingerprint() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observedFingerprint', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByObservedFingerprintDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observedFingerprint', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByObservedType() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observedType', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByObservedTypeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'observedType', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy> thenByPortDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByProfileRefCount() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileRefCount', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByProfileRefCountDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileRefCount', Sort.desc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByTrustRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'trustRevision', Sort.asc);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QAfterSortBy>
  thenByTrustRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'trustRevision', Sort.desc);
    });
  }
}

extension EndpointTrustQueryWhereDistinct
    on QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> {
  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> distinctByAcceptedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'acceptedAt');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct>
  distinctByAcceptedFingerprint({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'acceptedFingerprint',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct>
  distinctByAcceptedKeyBytes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'acceptedKeyBytes');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> distinctByAcceptedType({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'acceptedType', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> distinctByChanged() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'changed');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> distinctByDetectedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'detectedAt');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> distinctByEndpointId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'endpointId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> distinctByLastSeenAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'lastSeenAt');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct>
  distinctByNormalizedHost({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'normalizedHost',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct>
  distinctByObservationRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'observationRevision');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct>
  distinctByObservedFingerprint({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'observedFingerprint',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct>
  distinctByObservedKeyBytes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'observedKeyBytes');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> distinctByObservedType({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'observedType', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct> distinctByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'port');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct>
  distinctByProfileRefCount() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profileRefCount');
    });
  }

  QueryBuilder<EndpointTrust, EndpointTrust, QDistinct>
  distinctByTrustRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'trustRevision');
    });
  }
}

extension EndpointTrustQueryProperty
    on QueryBuilder<EndpointTrust, EndpointTrust, QQueryProperty> {
  QueryBuilder<EndpointTrust, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<EndpointTrust, int?, QQueryOperations> acceptedAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'acceptedAt');
    });
  }

  QueryBuilder<EndpointTrust, String?, QQueryOperations>
  acceptedFingerprintProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'acceptedFingerprint');
    });
  }

  QueryBuilder<EndpointTrust, List<int>?, QQueryOperations>
  acceptedKeyBytesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'acceptedKeyBytes');
    });
  }

  QueryBuilder<EndpointTrust, String?, QQueryOperations>
  acceptedTypeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'acceptedType');
    });
  }

  QueryBuilder<EndpointTrust, bool, QQueryOperations> changedProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'changed');
    });
  }

  QueryBuilder<EndpointTrust, int?, QQueryOperations> detectedAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'detectedAt');
    });
  }

  QueryBuilder<EndpointTrust, String, QQueryOperations> endpointIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'endpointId');
    });
  }

  QueryBuilder<EndpointTrust, int?, QQueryOperations> lastSeenAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'lastSeenAt');
    });
  }

  QueryBuilder<EndpointTrust, String, QQueryOperations>
  normalizedHostProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'normalizedHost');
    });
  }

  QueryBuilder<EndpointTrust, int, QQueryOperations>
  observationRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'observationRevision');
    });
  }

  QueryBuilder<EndpointTrust, String?, QQueryOperations>
  observedFingerprintProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'observedFingerprint');
    });
  }

  QueryBuilder<EndpointTrust, List<int>?, QQueryOperations>
  observedKeyBytesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'observedKeyBytes');
    });
  }

  QueryBuilder<EndpointTrust, String?, QQueryOperations>
  observedTypeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'observedType');
    });
  }

  QueryBuilder<EndpointTrust, int, QQueryOperations> portProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'port');
    });
  }

  QueryBuilder<EndpointTrust, int, QQueryOperations> profileRefCountProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profileRefCount');
    });
  }

  QueryBuilder<EndpointTrust, int, QQueryOperations> trustRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'trustRevision');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetMcpGrantCollection on Isar {
  IsarCollection<McpGrant> get mcpGrants => this.collection();
}

const McpGrantSchema = CollectionSchema(
  name: r'McpGrant',
  id: 3492188278306155320,
  properties: {
    r'authorizationEpoch': PropertySchema(
      id: 0,
      name: r'authorizationEpoch',
      type: IsarType.long,
    ),
    r'clientId': PropertySchema(
      id: 1,
      name: r'clientId',
      type: IsarType.string,
    ),
    r'createdAt': PropertySchema(
      id: 2,
      name: r'createdAt',
      type: IsarType.long,
    ),
    r'expiresAt': PropertySchema(
      id: 3,
      name: r'expiresAt',
      type: IsarType.long,
    ),
    r'exportPending': PropertySchema(
      id: 4,
      name: r'exportPending',
      type: IsarType.bool,
    ),
    r'grantVersion': PropertySchema(
      id: 5,
      name: r'grantVersion',
      type: IsarType.long,
    ),
    r'name': PropertySchema(id: 6, name: r'name', type: IsarType.string),
    r'ownerUserSid': PropertySchema(
      id: 7,
      name: r'ownerUserSid',
      type: IsarType.string,
    ),
    r'protectedSecret': PropertySchema(
      id: 8,
      name: r'protectedSecret',
      type: IsarType.byteList,
    ),
    r'revokedAt': PropertySchema(
      id: 9,
      name: r'revokedAt',
      type: IsarType.long,
    ),
  },

  estimateSize: _mcpGrantEstimateSize,
  serialize: _mcpGrantSerialize,
  deserialize: _mcpGrantDeserialize,
  deserializeProp: _mcpGrantDeserializeProp,
  idName: r'id',
  indexes: {
    r'clientId': IndexSchema(
      id: 2639372232964765565,
      name: r'clientId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'clientId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'expiresAt': IndexSchema(
      id: 4994901953235663716,
      name: r'expiresAt',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'expiresAt',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _mcpGrantGetId,
  getLinks: _mcpGrantGetLinks,
  attach: _mcpGrantAttach,
  version: '3.4.1',
);

int _mcpGrantEstimateSize(
  McpGrant object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.clientId.length * 3;
  bytesCount += 3 + object.name.length * 3;
  bytesCount += 3 + object.ownerUserSid.length * 3;
  bytesCount += 3 + object.protectedSecret.length;
  return bytesCount;
}

void _mcpGrantSerialize(
  McpGrant object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeLong(offsets[0], object.authorizationEpoch);
  writer.writeString(offsets[1], object.clientId);
  writer.writeLong(offsets[2], object.createdAt);
  writer.writeLong(offsets[3], object.expiresAt);
  writer.writeBool(offsets[4], object.exportPending);
  writer.writeLong(offsets[5], object.grantVersion);
  writer.writeString(offsets[6], object.name);
  writer.writeString(offsets[7], object.ownerUserSid);
  writer.writeByteList(offsets[8], object.protectedSecret);
  writer.writeLong(offsets[9], object.revokedAt);
}

McpGrant _mcpGrantDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = McpGrant();
  object.authorizationEpoch = reader.readLong(offsets[0]);
  object.clientId = reader.readString(offsets[1]);
  object.createdAt = reader.readLong(offsets[2]);
  object.expiresAt = reader.readLong(offsets[3]);
  object.exportPending = reader.readBool(offsets[4]);
  object.grantVersion = reader.readLong(offsets[5]);
  object.id = id;
  object.name = reader.readString(offsets[6]);
  object.ownerUserSid = reader.readString(offsets[7]);
  object.protectedSecret = reader.readByteList(offsets[8]) ?? [];
  object.revokedAt = reader.readLongOrNull(offsets[9]);
  return object;
}

P _mcpGrantDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readLong(offset)) as P;
    case 1:
      return (reader.readString(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readLong(offset)) as P;
    case 4:
      return (reader.readBool(offset)) as P;
    case 5:
      return (reader.readLong(offset)) as P;
    case 6:
      return (reader.readString(offset)) as P;
    case 7:
      return (reader.readString(offset)) as P;
    case 8:
      return (reader.readByteList(offset) ?? []) as P;
    case 9:
      return (reader.readLongOrNull(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _mcpGrantGetId(McpGrant object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _mcpGrantGetLinks(McpGrant object) {
  return [];
}

void _mcpGrantAttach(IsarCollection<dynamic> col, Id id, McpGrant object) {
  object.id = id;
}

extension McpGrantByIndex on IsarCollection<McpGrant> {
  Future<McpGrant?> getByClientId(String clientId) {
    return getByIndex(r'clientId', [clientId]);
  }

  McpGrant? getByClientIdSync(String clientId) {
    return getByIndexSync(r'clientId', [clientId]);
  }

  Future<bool> deleteByClientId(String clientId) {
    return deleteByIndex(r'clientId', [clientId]);
  }

  bool deleteByClientIdSync(String clientId) {
    return deleteByIndexSync(r'clientId', [clientId]);
  }

  Future<List<McpGrant?>> getAllByClientId(List<String> clientIdValues) {
    final values = clientIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'clientId', values);
  }

  List<McpGrant?> getAllByClientIdSync(List<String> clientIdValues) {
    final values = clientIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'clientId', values);
  }

  Future<int> deleteAllByClientId(List<String> clientIdValues) {
    final values = clientIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'clientId', values);
  }

  int deleteAllByClientIdSync(List<String> clientIdValues) {
    final values = clientIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'clientId', values);
  }

  Future<Id> putByClientId(McpGrant object) {
    return putByIndex(r'clientId', object);
  }

  Id putByClientIdSync(McpGrant object, {bool saveLinks = true}) {
    return putByIndexSync(r'clientId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByClientId(List<McpGrant> objects) {
    return putAllByIndex(r'clientId', objects);
  }

  List<Id> putAllByClientIdSync(
    List<McpGrant> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'clientId', objects, saveLinks: saveLinks);
  }
}

extension McpGrantQueryWhereSort on QueryBuilder<McpGrant, McpGrant, QWhere> {
  QueryBuilder<McpGrant, McpGrant, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhere> anyExpiresAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'expiresAt'),
      );
    });
  }
}

extension McpGrantQueryWhere on QueryBuilder<McpGrant, McpGrant, QWhereClause> {
  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> idGreaterThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> clientIdEqualTo(
    String clientId,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'clientId', value: [clientId]),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> clientIdNotEqualTo(
    String clientId,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId',
                lower: [],
                upper: [clientId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId',
                lower: [clientId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId',
                lower: [clientId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId',
                lower: [],
                upper: [clientId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> expiresAtEqualTo(
    int expiresAt,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'expiresAt', value: [expiresAt]),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> expiresAtNotEqualTo(
    int expiresAt,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'expiresAt',
                lower: [],
                upper: [expiresAt],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'expiresAt',
                lower: [expiresAt],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'expiresAt',
                lower: [expiresAt],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'expiresAt',
                lower: [],
                upper: [expiresAt],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> expiresAtGreaterThan(
    int expiresAt, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'expiresAt',
          lower: [expiresAt],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> expiresAtLessThan(
    int expiresAt, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'expiresAt',
          lower: [],
          upper: [expiresAt],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterWhereClause> expiresAtBetween(
    int lowerExpiresAt,
    int upperExpiresAt, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'expiresAt',
          lower: [lowerExpiresAt],
          includeLower: includeLower,
          upper: [upperExpiresAt],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension McpGrantQueryFilter
    on QueryBuilder<McpGrant, McpGrant, QFilterCondition> {
  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  authorizationEpochEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'authorizationEpoch', value: value),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  authorizationEpochGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'authorizationEpoch',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  authorizationEpochLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'authorizationEpoch',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  authorizationEpochBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'authorizationEpoch',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'clientId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'clientId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'clientId', value: ''),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> clientIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'clientId', value: ''),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> createdAtEqualTo(
    int value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'createdAt', value: value),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> createdAtGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> createdAtLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> createdAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'createdAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> expiresAtEqualTo(
    int value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'expiresAt', value: value),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> expiresAtGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'expiresAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> expiresAtLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'expiresAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> expiresAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'expiresAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> exportPendingEqualTo(
    bool value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'exportPending', value: value),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> grantVersionEqualTo(
    int value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'grantVersion', value: value),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  grantVersionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'grantVersion',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> grantVersionLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'grantVersion',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> grantVersionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'grantVersion',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> idGreaterThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'name',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'name',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'name', value: ''),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> nameIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'name', value: ''),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> ownerUserSidEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'ownerUserSid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  ownerUserSidGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'ownerUserSid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> ownerUserSidLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'ownerUserSid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> ownerUserSidBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'ownerUserSid',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  ownerUserSidStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'ownerUserSid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> ownerUserSidEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'ownerUserSid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> ownerUserSidContains(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'ownerUserSid',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> ownerUserSidMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'ownerUserSid',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  ownerUserSidIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'ownerUserSid', value: ''),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  ownerUserSidIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'ownerUserSid', value: ''),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'protectedSecret', value: value),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'protectedSecret',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'protectedSecret',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'protectedSecret',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedSecret', length, true, length, true);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedSecret', 0, true, 0, true);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedSecret', 0, false, 999999, true);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedSecret', 0, true, length, include);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedSecret',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition>
  protectedSecretLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedSecret',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> revokedAtIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'revokedAt'),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> revokedAtIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'revokedAt'),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> revokedAtEqualTo(
    int? value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'revokedAt', value: value),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> revokedAtGreaterThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'revokedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> revokedAtLessThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'revokedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterFilterCondition> revokedAtBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'revokedAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension McpGrantQueryObject
    on QueryBuilder<McpGrant, McpGrant, QFilterCondition> {}

extension McpGrantQueryLinks
    on QueryBuilder<McpGrant, McpGrant, QFilterCondition> {}

extension McpGrantQuerySortBy on QueryBuilder<McpGrant, McpGrant, QSortBy> {
  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByAuthorizationEpoch() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authorizationEpoch', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy>
  sortByAuthorizationEpochDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authorizationEpoch', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByClientId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByClientIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByExpiresAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'expiresAt', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByExpiresAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'expiresAt', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByExportPending() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'exportPending', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByExportPendingDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'exportPending', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByGrantVersion() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'grantVersion', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByGrantVersionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'grantVersion', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByOwnerUserSid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ownerUserSid', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByOwnerUserSidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ownerUserSid', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByRevokedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'revokedAt', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> sortByRevokedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'revokedAt', Sort.desc);
    });
  }
}

extension McpGrantQuerySortThenBy
    on QueryBuilder<McpGrant, McpGrant, QSortThenBy> {
  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByAuthorizationEpoch() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authorizationEpoch', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy>
  thenByAuthorizationEpochDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authorizationEpoch', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByClientId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByClientIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByExpiresAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'expiresAt', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByExpiresAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'expiresAt', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByExportPending() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'exportPending', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByExportPendingDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'exportPending', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByGrantVersion() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'grantVersion', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByGrantVersionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'grantVersion', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByOwnerUserSid() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ownerUserSid', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByOwnerUserSidDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ownerUserSid', Sort.desc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByRevokedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'revokedAt', Sort.asc);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QAfterSortBy> thenByRevokedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'revokedAt', Sort.desc);
    });
  }
}

extension McpGrantQueryWhereDistinct
    on QueryBuilder<McpGrant, McpGrant, QDistinct> {
  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByAuthorizationEpoch() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'authorizationEpoch');
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByClientId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'clientId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'createdAt');
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByExpiresAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'expiresAt');
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByExportPending() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'exportPending');
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByGrantVersion() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'grantVersion');
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByName({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'name', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByOwnerUserSid({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'ownerUserSid', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByProtectedSecret() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'protectedSecret');
    });
  }

  QueryBuilder<McpGrant, McpGrant, QDistinct> distinctByRevokedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'revokedAt');
    });
  }
}

extension McpGrantQueryProperty
    on QueryBuilder<McpGrant, McpGrant, QQueryProperty> {
  QueryBuilder<McpGrant, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<McpGrant, int, QQueryOperations> authorizationEpochProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'authorizationEpoch');
    });
  }

  QueryBuilder<McpGrant, String, QQueryOperations> clientIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'clientId');
    });
  }

  QueryBuilder<McpGrant, int, QQueryOperations> createdAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'createdAt');
    });
  }

  QueryBuilder<McpGrant, int, QQueryOperations> expiresAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'expiresAt');
    });
  }

  QueryBuilder<McpGrant, bool, QQueryOperations> exportPendingProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'exportPending');
    });
  }

  QueryBuilder<McpGrant, int, QQueryOperations> grantVersionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'grantVersion');
    });
  }

  QueryBuilder<McpGrant, String, QQueryOperations> nameProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'name');
    });
  }

  QueryBuilder<McpGrant, String, QQueryOperations> ownerUserSidProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'ownerUserSid');
    });
  }

  QueryBuilder<McpGrant, List<int>, QQueryOperations>
  protectedSecretProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'protectedSecret');
    });
  }

  QueryBuilder<McpGrant, int?, QQueryOperations> revokedAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'revokedAt');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetMutationReceiptCollection on Isar {
  IsarCollection<MutationReceipt> get mutationReceipts => this.collection();
}

const MutationReceiptSchema = CollectionSchema(
  name: r'MutationReceipt',
  id: 5484880928770155821,
  properties: {
    r'clientId': PropertySchema(
      id: 0,
      name: r'clientId',
      type: IsarType.string,
    ),
    r'committedDataRevision': PropertySchema(
      id: 1,
      name: r'committedDataRevision',
      type: IsarType.long,
    ),
    r'createdAt': PropertySchema(
      id: 2,
      name: r'createdAt',
      type: IsarType.long,
    ),
    r'entityIds': PropertySchema(
      id: 3,
      name: r'entityIds',
      type: IsarType.stringList,
    ),
    r'entityRevisions': PropertySchema(
      id: 4,
      name: r'entityRevisions',
      type: IsarType.longList,
    ),
    r'expiresAt': PropertySchema(
      id: 5,
      name: r'expiresAt',
      type: IsarType.long,
    ),
    r'method': PropertySchema(id: 6, name: r'method', type: IsarType.string),
    r'mutationId': PropertySchema(
      id: 7,
      name: r'mutationId',
      type: IsarType.string,
    ),
    r'payloadHmac': PropertySchema(
      id: 8,
      name: r'payloadHmac',
      type: IsarType.byteList,
    ),
    r'resultCode': PropertySchema(
      id: 9,
      name: r'resultCode',
      type: IsarType.string,
    ),
  },

  estimateSize: _mutationReceiptEstimateSize,
  serialize: _mutationReceiptSerialize,
  deserialize: _mutationReceiptDeserialize,
  deserializeProp: _mutationReceiptDeserializeProp,
  idName: r'id',
  indexes: {
    r'clientId_mutationId': IndexSchema(
      id: 2538256626640005166,
      name: r'clientId_mutationId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'clientId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
        IndexPropertySchema(
          name: r'mutationId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'expiresAt': IndexSchema(
      id: 4994901953235663716,
      name: r'expiresAt',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'expiresAt',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _mutationReceiptGetId,
  getLinks: _mutationReceiptGetLinks,
  attach: _mutationReceiptAttach,
  version: '3.4.1',
);

int _mutationReceiptEstimateSize(
  MutationReceipt object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.clientId.length * 3;
  bytesCount += 3 + object.entityIds.length * 3;
  {
    for (var i = 0; i < object.entityIds.length; i++) {
      final value = object.entityIds[i];
      bytesCount += value.length * 3;
    }
  }
  bytesCount += 3 + object.entityRevisions.length * 8;
  bytesCount += 3 + object.method.length * 3;
  bytesCount += 3 + object.mutationId.length * 3;
  bytesCount += 3 + object.payloadHmac.length;
  bytesCount += 3 + object.resultCode.length * 3;
  return bytesCount;
}

void _mutationReceiptSerialize(
  MutationReceipt object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.clientId);
  writer.writeLong(offsets[1], object.committedDataRevision);
  writer.writeLong(offsets[2], object.createdAt);
  writer.writeStringList(offsets[3], object.entityIds);
  writer.writeLongList(offsets[4], object.entityRevisions);
  writer.writeLong(offsets[5], object.expiresAt);
  writer.writeString(offsets[6], object.method);
  writer.writeString(offsets[7], object.mutationId);
  writer.writeByteList(offsets[8], object.payloadHmac);
  writer.writeString(offsets[9], object.resultCode);
}

MutationReceipt _mutationReceiptDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = MutationReceipt();
  object.clientId = reader.readString(offsets[0]);
  object.committedDataRevision = reader.readLong(offsets[1]);
  object.createdAt = reader.readLong(offsets[2]);
  object.entityIds = reader.readStringList(offsets[3]) ?? [];
  object.entityRevisions = reader.readLongList(offsets[4]) ?? [];
  object.expiresAt = reader.readLong(offsets[5]);
  object.id = id;
  object.method = reader.readString(offsets[6]);
  object.mutationId = reader.readString(offsets[7]);
  object.payloadHmac = reader.readByteList(offsets[8]) ?? [];
  object.resultCode = reader.readString(offsets[9]);
  return object;
}

P _mutationReceiptDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readString(offset)) as P;
    case 1:
      return (reader.readLong(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readStringList(offset) ?? []) as P;
    case 4:
      return (reader.readLongList(offset) ?? []) as P;
    case 5:
      return (reader.readLong(offset)) as P;
    case 6:
      return (reader.readString(offset)) as P;
    case 7:
      return (reader.readString(offset)) as P;
    case 8:
      return (reader.readByteList(offset) ?? []) as P;
    case 9:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _mutationReceiptGetId(MutationReceipt object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _mutationReceiptGetLinks(MutationReceipt object) {
  return [];
}

void _mutationReceiptAttach(
  IsarCollection<dynamic> col,
  Id id,
  MutationReceipt object,
) {
  object.id = id;
}

extension MutationReceiptByIndex on IsarCollection<MutationReceipt> {
  Future<MutationReceipt?> getByClientIdMutationId(
    String clientId,
    String mutationId,
  ) {
    return getByIndex(r'clientId_mutationId', [clientId, mutationId]);
  }

  MutationReceipt? getByClientIdMutationIdSync(
    String clientId,
    String mutationId,
  ) {
    return getByIndexSync(r'clientId_mutationId', [clientId, mutationId]);
  }

  Future<bool> deleteByClientIdMutationId(String clientId, String mutationId) {
    return deleteByIndex(r'clientId_mutationId', [clientId, mutationId]);
  }

  bool deleteByClientIdMutationIdSync(String clientId, String mutationId) {
    return deleteByIndexSync(r'clientId_mutationId', [clientId, mutationId]);
  }

  Future<List<MutationReceipt?>> getAllByClientIdMutationId(
    List<String> clientIdValues,
    List<String> mutationIdValues,
  ) {
    final len = clientIdValues.length;
    assert(
      mutationIdValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([clientIdValues[i], mutationIdValues[i]]);
    }

    return getAllByIndex(r'clientId_mutationId', values);
  }

  List<MutationReceipt?> getAllByClientIdMutationIdSync(
    List<String> clientIdValues,
    List<String> mutationIdValues,
  ) {
    final len = clientIdValues.length;
    assert(
      mutationIdValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([clientIdValues[i], mutationIdValues[i]]);
    }

    return getAllByIndexSync(r'clientId_mutationId', values);
  }

  Future<int> deleteAllByClientIdMutationId(
    List<String> clientIdValues,
    List<String> mutationIdValues,
  ) {
    final len = clientIdValues.length;
    assert(
      mutationIdValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([clientIdValues[i], mutationIdValues[i]]);
    }

    return deleteAllByIndex(r'clientId_mutationId', values);
  }

  int deleteAllByClientIdMutationIdSync(
    List<String> clientIdValues,
    List<String> mutationIdValues,
  ) {
    final len = clientIdValues.length;
    assert(
      mutationIdValues.length == len,
      'All index values must have the same length',
    );
    final values = <List<dynamic>>[];
    for (var i = 0; i < len; i++) {
      values.add([clientIdValues[i], mutationIdValues[i]]);
    }

    return deleteAllByIndexSync(r'clientId_mutationId', values);
  }

  Future<Id> putByClientIdMutationId(MutationReceipt object) {
    return putByIndex(r'clientId_mutationId', object);
  }

  Id putByClientIdMutationIdSync(
    MutationReceipt object, {
    bool saveLinks = true,
  }) {
    return putByIndexSync(r'clientId_mutationId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByClientIdMutationId(List<MutationReceipt> objects) {
    return putAllByIndex(r'clientId_mutationId', objects);
  }

  List<Id> putAllByClientIdMutationIdSync(
    List<MutationReceipt> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(
      r'clientId_mutationId',
      objects,
      saveLinks: saveLinks,
    );
  }
}

extension MutationReceiptQueryWhereSort
    on QueryBuilder<MutationReceipt, MutationReceipt, QWhere> {
  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhere> anyExpiresAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'expiresAt'),
      );
    });
  }
}

extension MutationReceiptQueryWhere
    on QueryBuilder<MutationReceipt, MutationReceipt, QWhereClause> {
  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause> idEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  clientIdEqualToAnyMutationId(String clientId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'clientId_mutationId',
          value: [clientId],
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  clientIdNotEqualToAnyMutationId(String clientId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId_mutationId',
                lower: [],
                upper: [clientId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId_mutationId',
                lower: [clientId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId_mutationId',
                lower: [clientId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId_mutationId',
                lower: [],
                upper: [clientId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  clientIdMutationIdEqualTo(String clientId, String mutationId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(
          indexName: r'clientId_mutationId',
          value: [clientId, mutationId],
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  clientIdEqualToMutationIdNotEqualTo(String clientId, String mutationId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId_mutationId',
                lower: [clientId],
                upper: [clientId, mutationId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId_mutationId',
                lower: [clientId, mutationId],
                includeLower: false,
                upper: [clientId],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId_mutationId',
                lower: [clientId, mutationId],
                includeLower: false,
                upper: [clientId],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'clientId_mutationId',
                lower: [clientId],
                upper: [clientId, mutationId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  expiresAtEqualTo(int expiresAt) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'expiresAt', value: [expiresAt]),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  expiresAtNotEqualTo(int expiresAt) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'expiresAt',
                lower: [],
                upper: [expiresAt],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'expiresAt',
                lower: [expiresAt],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'expiresAt',
                lower: [expiresAt],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'expiresAt',
                lower: [],
                upper: [expiresAt],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  expiresAtGreaterThan(int expiresAt, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'expiresAt',
          lower: [expiresAt],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  expiresAtLessThan(int expiresAt, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'expiresAt',
          lower: [],
          upper: [expiresAt],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterWhereClause>
  expiresAtBetween(
    int lowerExpiresAt,
    int upperExpiresAt, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'expiresAt',
          lower: [lowerExpiresAt],
          includeLower: includeLower,
          upper: [upperExpiresAt],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension MutationReceiptQueryFilter
    on QueryBuilder<MutationReceipt, MutationReceipt, QFilterCondition> {
  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'clientId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'clientId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'clientId', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  clientIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'clientId', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  committedDataRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'committedDataRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  committedDataRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'committedDataRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  committedDataRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'committedDataRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  committedDataRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'committedDataRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  createdAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'createdAt', value: value),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  createdAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  createdAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  createdAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'createdAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'entityIds',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'entityIds',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'entityIds',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'entityIds',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'entityIds',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'entityIds',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'entityIds',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'entityIds',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'entityIds', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsElementIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'entityIds', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityIds', length, true, length, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityIds', 0, true, 0, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityIds', 0, false, 999999, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityIds', 0, true, length, include);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityIds', length, include, 999999, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityIdsLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'entityIds',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'entityRevisions', value: value),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'entityRevisions',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'entityRevisions',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'entityRevisions',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityRevisions', length, true, length, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityRevisions', 0, true, 0, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityRevisions', 0, false, 999999, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'entityRevisions', 0, true, length, include);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'entityRevisions',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  entityRevisionsLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'entityRevisions',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  expiresAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'expiresAt', value: value),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  expiresAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'expiresAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  expiresAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'expiresAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  expiresAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'expiresAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'method',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'method',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'method',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'method',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'method',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'method',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'method',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'method',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'method', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  methodIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'method', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'mutationId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'mutationId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'mutationId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'mutationId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'mutationId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'mutationId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'mutationId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'mutationId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'mutationId', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  mutationIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'mutationId', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'payloadHmac', value: value),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'payloadHmac',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'payloadHmac',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'payloadHmac',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'payloadHmac', length, true, length, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'payloadHmac', 0, true, 0, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'payloadHmac', 0, false, 999999, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'payloadHmac', 0, true, length, include);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'payloadHmac', length, include, 999999, true);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  payloadHmacLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'payloadHmac',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'resultCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'resultCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'resultCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'resultCode',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'resultCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'resultCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'resultCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'resultCode',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'resultCode', value: ''),
      );
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterFilterCondition>
  resultCodeIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'resultCode', value: ''),
      );
    });
  }
}

extension MutationReceiptQueryObject
    on QueryBuilder<MutationReceipt, MutationReceipt, QFilterCondition> {}

extension MutationReceiptQueryLinks
    on QueryBuilder<MutationReceipt, MutationReceipt, QFilterCondition> {}

extension MutationReceiptQuerySortBy
    on QueryBuilder<MutationReceipt, MutationReceipt, QSortBy> {
  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByClientId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByClientIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByCommittedDataRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'committedDataRevision', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByCommittedDataRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'committedDataRevision', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByExpiresAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'expiresAt', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByExpiresAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'expiresAt', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy> sortByMethod() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'method', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByMethodDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'method', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByMutationId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mutationId', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByMutationIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mutationId', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByResultCode() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'resultCode', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  sortByResultCodeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'resultCode', Sort.desc);
    });
  }
}

extension MutationReceiptQuerySortThenBy
    on QueryBuilder<MutationReceipt, MutationReceipt, QSortThenBy> {
  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByClientId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByClientIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByCommittedDataRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'committedDataRevision', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByCommittedDataRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'committedDataRevision', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByExpiresAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'expiresAt', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByExpiresAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'expiresAt', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy> thenByMethod() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'method', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByMethodDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'method', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByMutationId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mutationId', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByMutationIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mutationId', Sort.desc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByResultCode() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'resultCode', Sort.asc);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QAfterSortBy>
  thenByResultCodeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'resultCode', Sort.desc);
    });
  }
}

extension MutationReceiptQueryWhereDistinct
    on QueryBuilder<MutationReceipt, MutationReceipt, QDistinct> {
  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct> distinctByClientId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'clientId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct>
  distinctByCommittedDataRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'committedDataRevision');
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct>
  distinctByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'createdAt');
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct>
  distinctByEntityIds() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'entityIds');
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct>
  distinctByEntityRevisions() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'entityRevisions');
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct>
  distinctByExpiresAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'expiresAt');
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct> distinctByMethod({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'method', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct>
  distinctByMutationId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'mutationId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct>
  distinctByPayloadHmac() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'payloadHmac');
    });
  }

  QueryBuilder<MutationReceipt, MutationReceipt, QDistinct>
  distinctByResultCode({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'resultCode', caseSensitive: caseSensitive);
    });
  }
}

extension MutationReceiptQueryProperty
    on QueryBuilder<MutationReceipt, MutationReceipt, QQueryProperty> {
  QueryBuilder<MutationReceipt, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<MutationReceipt, String, QQueryOperations> clientIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'clientId');
    });
  }

  QueryBuilder<MutationReceipt, int, QQueryOperations>
  committedDataRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'committedDataRevision');
    });
  }

  QueryBuilder<MutationReceipt, int, QQueryOperations> createdAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'createdAt');
    });
  }

  QueryBuilder<MutationReceipt, List<String>, QQueryOperations>
  entityIdsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'entityIds');
    });
  }

  QueryBuilder<MutationReceipt, List<int>, QQueryOperations>
  entityRevisionsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'entityRevisions');
    });
  }

  QueryBuilder<MutationReceipt, int, QQueryOperations> expiresAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'expiresAt');
    });
  }

  QueryBuilder<MutationReceipt, String, QQueryOperations> methodProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'method');
    });
  }

  QueryBuilder<MutationReceipt, String, QQueryOperations> mutationIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'mutationId');
    });
  }

  QueryBuilder<MutationReceipt, List<int>, QQueryOperations>
  payloadHmacProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'payloadHmac');
    });
  }

  QueryBuilder<MutationReceipt, String, QQueryOperations> resultCodeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'resultCode');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetSecurityStateCollection on Isar {
  IsarCollection<SecurityState> get securityStates => this.collection();
}

const SecurityStateSchema = CollectionSchema(
  name: r'SecurityState',
  id: -6009074615644932597,
  properties: {
    r'authorizationEpoch': PropertySchema(
      id: 0,
      name: r'authorizationEpoch',
      type: IsarType.long,
    ),
    r'lastAuthorizationUtc': PropertySchema(
      id: 1,
      name: r'lastAuthorizationUtc',
      type: IsarType.long,
    ),
    r'lastClockRollbackAt': PropertySchema(
      id: 2,
      name: r'lastClockRollbackAt',
      type: IsarType.long,
    ),
    r'minimumClockUtc': PropertySchema(
      id: 3,
      name: r'minimumClockUtc',
      type: IsarType.long,
    ),
    r'protectedReceiptHmacKey': PropertySchema(
      id: 4,
      name: r'protectedReceiptHmacKey',
      type: IsarType.byteList,
    ),
  },

  estimateSize: _securityStateEstimateSize,
  serialize: _securityStateSerialize,
  deserialize: _securityStateDeserialize,
  deserializeProp: _securityStateDeserializeProp,
  idName: r'id',
  indexes: {},
  links: {},
  embeddedSchemas: {},

  getId: _securityStateGetId,
  getLinks: _securityStateGetLinks,
  attach: _securityStateAttach,
  version: '3.4.1',
);

int _securityStateEstimateSize(
  SecurityState object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.protectedReceiptHmacKey.length;
  return bytesCount;
}

void _securityStateSerialize(
  SecurityState object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeLong(offsets[0], object.authorizationEpoch);
  writer.writeLong(offsets[1], object.lastAuthorizationUtc);
  writer.writeLong(offsets[2], object.lastClockRollbackAt);
  writer.writeLong(offsets[3], object.minimumClockUtc);
  writer.writeByteList(offsets[4], object.protectedReceiptHmacKey);
}

SecurityState _securityStateDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = SecurityState();
  object.authorizationEpoch = reader.readLong(offsets[0]);
  object.id = id;
  object.lastAuthorizationUtc = reader.readLong(offsets[1]);
  object.lastClockRollbackAt = reader.readLongOrNull(offsets[2]);
  object.minimumClockUtc = reader.readLong(offsets[3]);
  object.protectedReceiptHmacKey = reader.readByteList(offsets[4]) ?? [];
  return object;
}

P _securityStateDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readLong(offset)) as P;
    case 1:
      return (reader.readLong(offset)) as P;
    case 2:
      return (reader.readLongOrNull(offset)) as P;
    case 3:
      return (reader.readLong(offset)) as P;
    case 4:
      return (reader.readByteList(offset) ?? []) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _securityStateGetId(SecurityState object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _securityStateGetLinks(SecurityState object) {
  return [];
}

void _securityStateAttach(
  IsarCollection<dynamic> col,
  Id id,
  SecurityState object,
) {
  object.id = id;
}

extension SecurityStateQueryWhereSort
    on QueryBuilder<SecurityState, SecurityState, QWhere> {
  QueryBuilder<SecurityState, SecurityState, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension SecurityStateQueryWhere
    on QueryBuilder<SecurityState, SecurityState, QWhereClause> {
  QueryBuilder<SecurityState, SecurityState, QAfterWhereClause> idEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterWhereClause> idNotEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterWhereClause> idGreaterThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension SecurityStateQueryFilter
    on QueryBuilder<SecurityState, SecurityState, QFilterCondition> {
  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  authorizationEpochEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'authorizationEpoch', value: value),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  authorizationEpochGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'authorizationEpoch',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  authorizationEpochLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'authorizationEpoch',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  authorizationEpochBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'authorizationEpoch',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition> idEqualTo(
    Id value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition> idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastAuthorizationUtcEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'lastAuthorizationUtc',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastAuthorizationUtcGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'lastAuthorizationUtc',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastAuthorizationUtcLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'lastAuthorizationUtc',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastAuthorizationUtcBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'lastAuthorizationUtc',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastClockRollbackAtIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'lastClockRollbackAt'),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastClockRollbackAtIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'lastClockRollbackAt'),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastClockRollbackAtEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'lastClockRollbackAt', value: value),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastClockRollbackAtGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'lastClockRollbackAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastClockRollbackAtLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'lastClockRollbackAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  lastClockRollbackAtBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'lastClockRollbackAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  minimumClockUtcEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'minimumClockUtc', value: value),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  minimumClockUtcGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'minimumClockUtc',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  minimumClockUtcLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'minimumClockUtc',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  minimumClockUtcBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'minimumClockUtc',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'protectedReceiptHmacKey',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'protectedReceiptHmacKey',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'protectedReceiptHmacKey',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'protectedReceiptHmacKey',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedReceiptHmacKey',
        length,
        true,
        length,
        true,
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedReceiptHmacKey', 0, true, 0, true);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedReceiptHmacKey',
        0,
        false,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedReceiptHmacKey',
        0,
        true,
        length,
        include,
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedReceiptHmacKey',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterFilterCondition>
  protectedReceiptHmacKeyLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedReceiptHmacKey',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }
}

extension SecurityStateQueryObject
    on QueryBuilder<SecurityState, SecurityState, QFilterCondition> {}

extension SecurityStateQueryLinks
    on QueryBuilder<SecurityState, SecurityState, QFilterCondition> {}

extension SecurityStateQuerySortBy
    on QueryBuilder<SecurityState, SecurityState, QSortBy> {
  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  sortByAuthorizationEpoch() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authorizationEpoch', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  sortByAuthorizationEpochDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authorizationEpoch', Sort.desc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  sortByLastAuthorizationUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastAuthorizationUtc', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  sortByLastAuthorizationUtcDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastAuthorizationUtc', Sort.desc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  sortByLastClockRollbackAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastClockRollbackAt', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  sortByLastClockRollbackAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastClockRollbackAt', Sort.desc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  sortByMinimumClockUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'minimumClockUtc', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  sortByMinimumClockUtcDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'minimumClockUtc', Sort.desc);
    });
  }
}

extension SecurityStateQuerySortThenBy
    on QueryBuilder<SecurityState, SecurityState, QSortThenBy> {
  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  thenByAuthorizationEpoch() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authorizationEpoch', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  thenByAuthorizationEpochDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'authorizationEpoch', Sort.desc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  thenByLastAuthorizationUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastAuthorizationUtc', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  thenByLastAuthorizationUtcDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastAuthorizationUtc', Sort.desc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  thenByLastClockRollbackAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastClockRollbackAt', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  thenByLastClockRollbackAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastClockRollbackAt', Sort.desc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  thenByMinimumClockUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'minimumClockUtc', Sort.asc);
    });
  }

  QueryBuilder<SecurityState, SecurityState, QAfterSortBy>
  thenByMinimumClockUtcDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'minimumClockUtc', Sort.desc);
    });
  }
}

extension SecurityStateQueryWhereDistinct
    on QueryBuilder<SecurityState, SecurityState, QDistinct> {
  QueryBuilder<SecurityState, SecurityState, QDistinct>
  distinctByAuthorizationEpoch() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'authorizationEpoch');
    });
  }

  QueryBuilder<SecurityState, SecurityState, QDistinct>
  distinctByLastAuthorizationUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'lastAuthorizationUtc');
    });
  }

  QueryBuilder<SecurityState, SecurityState, QDistinct>
  distinctByLastClockRollbackAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'lastClockRollbackAt');
    });
  }

  QueryBuilder<SecurityState, SecurityState, QDistinct>
  distinctByMinimumClockUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'minimumClockUtc');
    });
  }

  QueryBuilder<SecurityState, SecurityState, QDistinct>
  distinctByProtectedReceiptHmacKey() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'protectedReceiptHmacKey');
    });
  }
}

extension SecurityStateQueryProperty
    on QueryBuilder<SecurityState, SecurityState, QQueryProperty> {
  QueryBuilder<SecurityState, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<SecurityState, int, QQueryOperations>
  authorizationEpochProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'authorizationEpoch');
    });
  }

  QueryBuilder<SecurityState, int, QQueryOperations>
  lastAuthorizationUtcProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'lastAuthorizationUtc');
    });
  }

  QueryBuilder<SecurityState, int?, QQueryOperations>
  lastClockRollbackAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'lastClockRollbackAt');
    });
  }

  QueryBuilder<SecurityState, int, QQueryOperations> minimumClockUtcProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'minimumClockUtc');
    });
  }

  QueryBuilder<SecurityState, List<int>, QQueryOperations>
  protectedReceiptHmacKeyProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'protectedReceiptHmacKey');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetMonitoringHistoryRecordCollection on Isar {
  IsarCollection<MonitoringHistoryRecord> get monitoringHistoryRecords =>
      this.collection();
}

const MonitoringHistoryRecordSchema = CollectionSchema(
  name: r'MonitoringHistoryRecord',
  id: 893806302993831305,
  properties: {
    r'connectionRevision': PropertySchema(
      id: 0,
      name: r'connectionRevision',
      type: IsarType.long,
    ),
    r'payload': PropertySchema(id: 1, name: r'payload', type: IsarType.string),
    r'profileId': PropertySchema(
      id: 2,
      name: r'profileId',
      type: IsarType.string,
    ),
  },

  estimateSize: _monitoringHistoryRecordEstimateSize,
  serialize: _monitoringHistoryRecordSerialize,
  deserialize: _monitoringHistoryRecordDeserialize,
  deserializeProp: _monitoringHistoryRecordDeserializeProp,
  idName: r'id',
  indexes: {
    r'profileId': IndexSchema(
      id: 6052971939042612300,
      name: r'profileId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'profileId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _monitoringHistoryRecordGetId,
  getLinks: _monitoringHistoryRecordGetLinks,
  attach: _monitoringHistoryRecordAttach,
  version: '3.4.1',
);

int _monitoringHistoryRecordEstimateSize(
  MonitoringHistoryRecord object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.payload.length * 3;
  bytesCount += 3 + object.profileId.length * 3;
  return bytesCount;
}

void _monitoringHistoryRecordSerialize(
  MonitoringHistoryRecord object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeLong(offsets[0], object.connectionRevision);
  writer.writeString(offsets[1], object.payload);
  writer.writeString(offsets[2], object.profileId);
}

MonitoringHistoryRecord _monitoringHistoryRecordDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = MonitoringHistoryRecord();
  object.connectionRevision = reader.readLong(offsets[0]);
  object.id = id;
  object.payload = reader.readString(offsets[1]);
  object.profileId = reader.readString(offsets[2]);
  return object;
}

P _monitoringHistoryRecordDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readLong(offset)) as P;
    case 1:
      return (reader.readString(offset)) as P;
    case 2:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _monitoringHistoryRecordGetId(MonitoringHistoryRecord object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _monitoringHistoryRecordGetLinks(
  MonitoringHistoryRecord object,
) {
  return [];
}

void _monitoringHistoryRecordAttach(
  IsarCollection<dynamic> col,
  Id id,
  MonitoringHistoryRecord object,
) {
  object.id = id;
}

extension MonitoringHistoryRecordByIndex
    on IsarCollection<MonitoringHistoryRecord> {
  Future<MonitoringHistoryRecord?> getByProfileId(String profileId) {
    return getByIndex(r'profileId', [profileId]);
  }

  MonitoringHistoryRecord? getByProfileIdSync(String profileId) {
    return getByIndexSync(r'profileId', [profileId]);
  }

  Future<bool> deleteByProfileId(String profileId) {
    return deleteByIndex(r'profileId', [profileId]);
  }

  bool deleteByProfileIdSync(String profileId) {
    return deleteByIndexSync(r'profileId', [profileId]);
  }

  Future<List<MonitoringHistoryRecord?>> getAllByProfileId(
    List<String> profileIdValues,
  ) {
    final values = profileIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'profileId', values);
  }

  List<MonitoringHistoryRecord?> getAllByProfileIdSync(
    List<String> profileIdValues,
  ) {
    final values = profileIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'profileId', values);
  }

  Future<int> deleteAllByProfileId(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'profileId', values);
  }

  int deleteAllByProfileIdSync(List<String> profileIdValues) {
    final values = profileIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'profileId', values);
  }

  Future<Id> putByProfileId(MonitoringHistoryRecord object) {
    return putByIndex(r'profileId', object);
  }

  Id putByProfileIdSync(
    MonitoringHistoryRecord object, {
    bool saveLinks = true,
  }) {
    return putByIndexSync(r'profileId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByProfileId(List<MonitoringHistoryRecord> objects) {
    return putAllByIndex(r'profileId', objects);
  }

  List<Id> putAllByProfileIdSync(
    List<MonitoringHistoryRecord> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'profileId', objects, saveLinks: saveLinks);
  }
}

extension MonitoringHistoryRecordQueryWhereSort
    on QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QWhere> {
  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterWhere>
  anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension MonitoringHistoryRecordQueryWhere
    on
        QueryBuilder<
          MonitoringHistoryRecord,
          MonitoringHistoryRecord,
          QWhereClause
        > {
  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterWhereClause
  >
  idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterWhereClause
  >
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterWhereClause
  >
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterWhereClause
  >
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterWhereClause
  >
  idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterWhereClause
  >
  profileIdEqualTo(String profileId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'profileId', value: [profileId]),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterWhereClause
  >
  profileIdNotEqualTo(String profileId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            );
      }
    });
  }
}

extension MonitoringHistoryRecordQueryFilter
    on
        QueryBuilder<
          MonitoringHistoryRecord,
          MonitoringHistoryRecord,
          QFilterCondition
        > {
  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  connectionRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'connectionRevision', value: value),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  connectionRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'connectionRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  connectionRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'connectionRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  connectionRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'connectionRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'payload',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'payload',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'payload', value: ''),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  payloadIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'payload', value: ''),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profileId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'profileId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<
    MonitoringHistoryRecord,
    MonitoringHistoryRecord,
    QAfterFilterCondition
  >
  profileIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'profileId', value: ''),
      );
    });
  }
}

extension MonitoringHistoryRecordQueryObject
    on
        QueryBuilder<
          MonitoringHistoryRecord,
          MonitoringHistoryRecord,
          QFilterCondition
        > {}

extension MonitoringHistoryRecordQueryLinks
    on
        QueryBuilder<
          MonitoringHistoryRecord,
          MonitoringHistoryRecord,
          QFilterCondition
        > {}

extension MonitoringHistoryRecordQuerySortBy
    on QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QSortBy> {
  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  sortByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.asc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  sortByConnectionRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.desc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  sortByPayload() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payload', Sort.asc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  sortByPayloadDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payload', Sort.desc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  sortByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  sortByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }
}

extension MonitoringHistoryRecordQuerySortThenBy
    on
        QueryBuilder<
          MonitoringHistoryRecord,
          MonitoringHistoryRecord,
          QSortThenBy
        > {
  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  thenByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.asc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  thenByConnectionRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.desc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  thenByPayload() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payload', Sort.asc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  thenByPayloadDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payload', Sort.desc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  thenByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QAfterSortBy>
  thenByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }
}

extension MonitoringHistoryRecordQueryWhereDistinct
    on
        QueryBuilder<
          MonitoringHistoryRecord,
          MonitoringHistoryRecord,
          QDistinct
        > {
  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QDistinct>
  distinctByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'connectionRevision');
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QDistinct>
  distinctByPayload({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'payload', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<MonitoringHistoryRecord, MonitoringHistoryRecord, QDistinct>
  distinctByProfileId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profileId', caseSensitive: caseSensitive);
    });
  }
}

extension MonitoringHistoryRecordQueryProperty
    on
        QueryBuilder<
          MonitoringHistoryRecord,
          MonitoringHistoryRecord,
          QQueryProperty
        > {
  QueryBuilder<MonitoringHistoryRecord, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<MonitoringHistoryRecord, int, QQueryOperations>
  connectionRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'connectionRevision');
    });
  }

  QueryBuilder<MonitoringHistoryRecord, String, QQueryOperations>
  payloadProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'payload');
    });
  }

  QueryBuilder<MonitoringHistoryRecord, String, QQueryOperations>
  profileIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profileId');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetJournalSourceCollection on Isar {
  IsarCollection<JournalSource> get journalSources => this.collection();
}

const JournalSourceSchema = CollectionSchema(
  name: r'JournalSource',
  id: -2261090565921168824,
  properties: {
    r'connectionRevision': PropertySchema(
      id: 0,
      name: r'connectionRevision',
      type: IsarType.long,
    ),
    r'enabled': PropertySchema(id: 1, name: r'enabled', type: IsarType.bool),
    r'kind': PropertySchema(id: 2, name: r'kind', type: IsarType.string),
    r'name': PropertySchema(id: 3, name: r'name', type: IsarType.string),
    r'payload': PropertySchema(id: 4, name: r'payload', type: IsarType.string),
    r'profileId': PropertySchema(
      id: 5,
      name: r'profileId',
      type: IsarType.string,
    ),
    r'sourceId': PropertySchema(
      id: 6,
      name: r'sourceId',
      type: IsarType.string,
    ),
    r'target': PropertySchema(id: 7, name: r'target', type: IsarType.string),
  },

  estimateSize: _journalSourceEstimateSize,
  serialize: _journalSourceSerialize,
  deserialize: _journalSourceDeserialize,
  deserializeProp: _journalSourceDeserializeProp,
  idName: r'id',
  indexes: {
    r'sourceId': IndexSchema(
      id: 2155220942429093580,
      name: r'sourceId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'sourceId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'profileId': IndexSchema(
      id: 6052971939042612300,
      name: r'profileId',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'profileId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _journalSourceGetId,
  getLinks: _journalSourceGetLinks,
  attach: _journalSourceAttach,
  version: '3.4.1',
);

int _journalSourceEstimateSize(
  JournalSource object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.kind.length * 3;
  bytesCount += 3 + object.name.length * 3;
  bytesCount += 3 + object.payload.length * 3;
  bytesCount += 3 + object.profileId.length * 3;
  bytesCount += 3 + object.sourceId.length * 3;
  bytesCount += 3 + object.target.length * 3;
  return bytesCount;
}

void _journalSourceSerialize(
  JournalSource object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeLong(offsets[0], object.connectionRevision);
  writer.writeBool(offsets[1], object.enabled);
  writer.writeString(offsets[2], object.kind);
  writer.writeString(offsets[3], object.name);
  writer.writeString(offsets[4], object.payload);
  writer.writeString(offsets[5], object.profileId);
  writer.writeString(offsets[6], object.sourceId);
  writer.writeString(offsets[7], object.target);
}

JournalSource _journalSourceDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = JournalSource();
  object.connectionRevision = reader.readLong(offsets[0]);
  object.enabled = reader.readBool(offsets[1]);
  object.id = id;
  object.kind = reader.readString(offsets[2]);
  object.name = reader.readString(offsets[3]);
  object.payload = reader.readString(offsets[4]);
  object.profileId = reader.readString(offsets[5]);
  object.sourceId = reader.readString(offsets[6]);
  object.target = reader.readString(offsets[7]);
  return object;
}

P _journalSourceDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readLong(offset)) as P;
    case 1:
      return (reader.readBool(offset)) as P;
    case 2:
      return (reader.readString(offset)) as P;
    case 3:
      return (reader.readString(offset)) as P;
    case 4:
      return (reader.readString(offset)) as P;
    case 5:
      return (reader.readString(offset)) as P;
    case 6:
      return (reader.readString(offset)) as P;
    case 7:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _journalSourceGetId(JournalSource object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _journalSourceGetLinks(JournalSource object) {
  return [];
}

void _journalSourceAttach(
  IsarCollection<dynamic> col,
  Id id,
  JournalSource object,
) {
  object.id = id;
}

extension JournalSourceByIndex on IsarCollection<JournalSource> {
  Future<JournalSource?> getBySourceId(String sourceId) {
    return getByIndex(r'sourceId', [sourceId]);
  }

  JournalSource? getBySourceIdSync(String sourceId) {
    return getByIndexSync(r'sourceId', [sourceId]);
  }

  Future<bool> deleteBySourceId(String sourceId) {
    return deleteByIndex(r'sourceId', [sourceId]);
  }

  bool deleteBySourceIdSync(String sourceId) {
    return deleteByIndexSync(r'sourceId', [sourceId]);
  }

  Future<List<JournalSource?>> getAllBySourceId(List<String> sourceIdValues) {
    final values = sourceIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'sourceId', values);
  }

  List<JournalSource?> getAllBySourceIdSync(List<String> sourceIdValues) {
    final values = sourceIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'sourceId', values);
  }

  Future<int> deleteAllBySourceId(List<String> sourceIdValues) {
    final values = sourceIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'sourceId', values);
  }

  int deleteAllBySourceIdSync(List<String> sourceIdValues) {
    final values = sourceIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'sourceId', values);
  }

  Future<Id> putBySourceId(JournalSource object) {
    return putByIndex(r'sourceId', object);
  }

  Id putBySourceIdSync(JournalSource object, {bool saveLinks = true}) {
    return putByIndexSync(r'sourceId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllBySourceId(List<JournalSource> objects) {
    return putAllByIndex(r'sourceId', objects);
  }

  List<Id> putAllBySourceIdSync(
    List<JournalSource> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'sourceId', objects, saveLinks: saveLinks);
  }
}

extension JournalSourceQueryWhereSort
    on QueryBuilder<JournalSource, JournalSource, QWhere> {
  QueryBuilder<JournalSource, JournalSource, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension JournalSourceQueryWhere
    on QueryBuilder<JournalSource, JournalSource, QWhereClause> {
  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause> idEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause> idNotEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause> idGreaterThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause> sourceIdEqualTo(
    String sourceId,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'sourceId', value: [sourceId]),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause>
  sourceIdNotEqualTo(String sourceId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'sourceId',
                lower: [],
                upper: [sourceId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'sourceId',
                lower: [sourceId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'sourceId',
                lower: [sourceId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'sourceId',
                lower: [],
                upper: [sourceId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause>
  profileIdEqualTo(String profileId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'profileId', value: [profileId]),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterWhereClause>
  profileIdNotEqualTo(String profileId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            );
      }
    });
  }
}

extension JournalSourceQueryFilter
    on QueryBuilder<JournalSource, JournalSource, QFilterCondition> {
  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  connectionRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'connectionRevision', value: value),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  connectionRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'connectionRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  connectionRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'connectionRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  connectionRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'connectionRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  enabledEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'enabled', value: value),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> idEqualTo(
    Id value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> kindEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  kindGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  kindLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> kindBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'kind',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  kindStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  kindEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  kindContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> kindMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'kind',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  kindIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'kind', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  kindIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'kind', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> nameEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  nameGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  nameLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> nameBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'name',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  nameStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  nameEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  nameContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition> nameMatches(
    String pattern, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'name',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  nameIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'name', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  nameIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'name', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'payload',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'payload',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'payload',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'payload', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  payloadIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'payload', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profileId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'profileId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  profileIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'sourceId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'sourceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'sourceId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'sourceId', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  sourceIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'sourceId', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'target',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'target',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'target',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'target',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'target',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'target',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'target',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'target',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'target', value: ''),
      );
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterFilterCondition>
  targetIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'target', value: ''),
      );
    });
  }
}

extension JournalSourceQueryObject
    on QueryBuilder<JournalSource, JournalSource, QFilterCondition> {}

extension JournalSourceQueryLinks
    on QueryBuilder<JournalSource, JournalSource, QFilterCondition> {}

extension JournalSourceQuerySortBy
    on QueryBuilder<JournalSource, JournalSource, QSortBy> {
  QueryBuilder<JournalSource, JournalSource, QAfterSortBy>
  sortByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy>
  sortByConnectionRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByPayload() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payload', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByPayloadDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payload', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy>
  sortByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortBySourceId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceId', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy>
  sortBySourceIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceId', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByTarget() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'target', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> sortByTargetDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'target', Sort.desc);
    });
  }
}

extension JournalSourceQuerySortThenBy
    on QueryBuilder<JournalSource, JournalSource, QSortThenBy> {
  QueryBuilder<JournalSource, JournalSource, QAfterSortBy>
  thenByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy>
  thenByConnectionRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'connectionRevision', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByPayload() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payload', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByPayloadDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'payload', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy>
  thenByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenBySourceId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceId', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy>
  thenBySourceIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceId', Sort.desc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByTarget() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'target', Sort.asc);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QAfterSortBy> thenByTargetDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'target', Sort.desc);
    });
  }
}

extension JournalSourceQueryWhereDistinct
    on QueryBuilder<JournalSource, JournalSource, QDistinct> {
  QueryBuilder<JournalSource, JournalSource, QDistinct>
  distinctByConnectionRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'connectionRevision');
    });
  }

  QueryBuilder<JournalSource, JournalSource, QDistinct> distinctByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'enabled');
    });
  }

  QueryBuilder<JournalSource, JournalSource, QDistinct> distinctByKind({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'kind', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QDistinct> distinctByName({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'name', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QDistinct> distinctByPayload({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'payload', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QDistinct> distinctByProfileId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profileId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QDistinct> distinctBySourceId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'sourceId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<JournalSource, JournalSource, QDistinct> distinctByTarget({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'target', caseSensitive: caseSensitive);
    });
  }
}

extension JournalSourceQueryProperty
    on QueryBuilder<JournalSource, JournalSource, QQueryProperty> {
  QueryBuilder<JournalSource, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<JournalSource, int, QQueryOperations>
  connectionRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'connectionRevision');
    });
  }

  QueryBuilder<JournalSource, bool, QQueryOperations> enabledProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'enabled');
    });
  }

  QueryBuilder<JournalSource, String, QQueryOperations> kindProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'kind');
    });
  }

  QueryBuilder<JournalSource, String, QQueryOperations> nameProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'name');
    });
  }

  QueryBuilder<JournalSource, String, QQueryOperations> payloadProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'payload');
    });
  }

  QueryBuilder<JournalSource, String, QQueryOperations> profileIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profileId');
    });
  }

  QueryBuilder<JournalSource, String, QQueryOperations> sourceIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'sourceId');
    });
  }

  QueryBuilder<JournalSource, String, QQueryOperations> targetProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'target');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetSoftwareCardRecordCollection on Isar {
  IsarCollection<SoftwareCardRecord> get softwareCardRecords =>
      this.collection();
}

const SoftwareCardRecordSchema = CollectionSchema(
  name: r'SoftwareCardRecord',
  id: -7341559130891345665,
  properties: {
    r'configPaths': PropertySchema(
      id: 0,
      name: r'configPaths',
      type: IsarType.stringList,
    ),
    r'createdAt': PropertySchema(
      id: 1,
      name: r'createdAt',
      type: IsarType.long,
    ),
    r'dataPaths': PropertySchema(
      id: 2,
      name: r'dataPaths',
      type: IsarType.stringList,
    ),
    r'endpointId': PropertySchema(
      id: 3,
      name: r'endpointId',
      type: IsarType.string,
    ),
    r'host': PropertySchema(id: 4, name: r'host', type: IsarType.string),
    r'name': PropertySchema(id: 5, name: r'name', type: IsarType.string),
    r'port': PropertySchema(id: 6, name: r'port', type: IsarType.long),
    r'profileId': PropertySchema(
      id: 7,
      name: r'profileId',
      type: IsarType.string,
    ),
    r'revision': PropertySchema(id: 8, name: r'revision', type: IsarType.long),
    r'service': PropertySchema(id: 9, name: r'service', type: IsarType.string),
    r'softwareId': PropertySchema(
      id: 10,
      name: r'softwareId',
      type: IsarType.string,
    ),
    r'updateInstructions': PropertySchema(
      id: 11,
      name: r'updateInstructions',
      type: IsarType.string,
    ),
    r'updatedAt': PropertySchema(
      id: 12,
      name: r'updatedAt',
      type: IsarType.long,
    ),
    r'username': PropertySchema(
      id: 13,
      name: r'username',
      type: IsarType.string,
    ),
    r'version': PropertySchema(id: 14, name: r'version', type: IsarType.string),
  },

  estimateSize: _softwareCardRecordEstimateSize,
  serialize: _softwareCardRecordSerialize,
  deserialize: _softwareCardRecordDeserialize,
  deserializeProp: _softwareCardRecordDeserializeProp,
  idName: r'id',
  indexes: {
    r'softwareId': IndexSchema(
      id: 3379527538188932991,
      name: r'softwareId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'softwareId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'profileId': IndexSchema(
      id: 6052971939042612300,
      name: r'profileId',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'profileId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'createdAt': IndexSchema(
      id: -3433535483987302584,
      name: r'createdAt',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'createdAt',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _softwareCardRecordGetId,
  getLinks: _softwareCardRecordGetLinks,
  attach: _softwareCardRecordAttach,
  version: '3.4.1',
);

int _softwareCardRecordEstimateSize(
  SoftwareCardRecord object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.configPaths.length * 3;
  {
    for (var i = 0; i < object.configPaths.length; i++) {
      final value = object.configPaths[i];
      bytesCount += value.length * 3;
    }
  }
  bytesCount += 3 + object.dataPaths.length * 3;
  {
    for (var i = 0; i < object.dataPaths.length; i++) {
      final value = object.dataPaths[i];
      bytesCount += value.length * 3;
    }
  }
  bytesCount += 3 + object.endpointId.length * 3;
  bytesCount += 3 + object.host.length * 3;
  bytesCount += 3 + object.name.length * 3;
  bytesCount += 3 + object.profileId.length * 3;
  {
    final value = object.service;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.softwareId.length * 3;
  {
    final value = object.updateInstructions;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.username.length * 3;
  {
    final value = object.version;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  return bytesCount;
}

void _softwareCardRecordSerialize(
  SoftwareCardRecord object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeStringList(offsets[0], object.configPaths);
  writer.writeLong(offsets[1], object.createdAt);
  writer.writeStringList(offsets[2], object.dataPaths);
  writer.writeString(offsets[3], object.endpointId);
  writer.writeString(offsets[4], object.host);
  writer.writeString(offsets[5], object.name);
  writer.writeLong(offsets[6], object.port);
  writer.writeString(offsets[7], object.profileId);
  writer.writeLong(offsets[8], object.revision);
  writer.writeString(offsets[9], object.service);
  writer.writeString(offsets[10], object.softwareId);
  writer.writeString(offsets[11], object.updateInstructions);
  writer.writeLong(offsets[12], object.updatedAt);
  writer.writeString(offsets[13], object.username);
  writer.writeString(offsets[14], object.version);
}

SoftwareCardRecord _softwareCardRecordDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = SoftwareCardRecord();
  object.configPaths = reader.readStringList(offsets[0]) ?? [];
  object.createdAt = reader.readLong(offsets[1]);
  object.dataPaths = reader.readStringList(offsets[2]) ?? [];
  object.endpointId = reader.readString(offsets[3]);
  object.host = reader.readString(offsets[4]);
  object.id = id;
  object.name = reader.readString(offsets[5]);
  object.port = reader.readLong(offsets[6]);
  object.profileId = reader.readString(offsets[7]);
  object.revision = reader.readLong(offsets[8]);
  object.service = reader.readStringOrNull(offsets[9]);
  object.softwareId = reader.readString(offsets[10]);
  object.updateInstructions = reader.readStringOrNull(offsets[11]);
  object.updatedAt = reader.readLong(offsets[12]);
  object.username = reader.readString(offsets[13]);
  object.version = reader.readStringOrNull(offsets[14]);
  return object;
}

P _softwareCardRecordDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readStringList(offset) ?? []) as P;
    case 1:
      return (reader.readLong(offset)) as P;
    case 2:
      return (reader.readStringList(offset) ?? []) as P;
    case 3:
      return (reader.readString(offset)) as P;
    case 4:
      return (reader.readString(offset)) as P;
    case 5:
      return (reader.readString(offset)) as P;
    case 6:
      return (reader.readLong(offset)) as P;
    case 7:
      return (reader.readString(offset)) as P;
    case 8:
      return (reader.readLong(offset)) as P;
    case 9:
      return (reader.readStringOrNull(offset)) as P;
    case 10:
      return (reader.readString(offset)) as P;
    case 11:
      return (reader.readStringOrNull(offset)) as P;
    case 12:
      return (reader.readLong(offset)) as P;
    case 13:
      return (reader.readString(offset)) as P;
    case 14:
      return (reader.readStringOrNull(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _softwareCardRecordGetId(SoftwareCardRecord object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _softwareCardRecordGetLinks(
  SoftwareCardRecord object,
) {
  return [];
}

void _softwareCardRecordAttach(
  IsarCollection<dynamic> col,
  Id id,
  SoftwareCardRecord object,
) {
  object.id = id;
}

extension SoftwareCardRecordByIndex on IsarCollection<SoftwareCardRecord> {
  Future<SoftwareCardRecord?> getBySoftwareId(String softwareId) {
    return getByIndex(r'softwareId', [softwareId]);
  }

  SoftwareCardRecord? getBySoftwareIdSync(String softwareId) {
    return getByIndexSync(r'softwareId', [softwareId]);
  }

  Future<bool> deleteBySoftwareId(String softwareId) {
    return deleteByIndex(r'softwareId', [softwareId]);
  }

  bool deleteBySoftwareIdSync(String softwareId) {
    return deleteByIndexSync(r'softwareId', [softwareId]);
  }

  Future<List<SoftwareCardRecord?>> getAllBySoftwareId(
    List<String> softwareIdValues,
  ) {
    final values = softwareIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'softwareId', values);
  }

  List<SoftwareCardRecord?> getAllBySoftwareIdSync(
    List<String> softwareIdValues,
  ) {
    final values = softwareIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'softwareId', values);
  }

  Future<int> deleteAllBySoftwareId(List<String> softwareIdValues) {
    final values = softwareIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'softwareId', values);
  }

  int deleteAllBySoftwareIdSync(List<String> softwareIdValues) {
    final values = softwareIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'softwareId', values);
  }

  Future<Id> putBySoftwareId(SoftwareCardRecord object) {
    return putByIndex(r'softwareId', object);
  }

  Id putBySoftwareIdSync(SoftwareCardRecord object, {bool saveLinks = true}) {
    return putByIndexSync(r'softwareId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllBySoftwareId(List<SoftwareCardRecord> objects) {
    return putAllByIndex(r'softwareId', objects);
  }

  List<Id> putAllBySoftwareIdSync(
    List<SoftwareCardRecord> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'softwareId', objects, saveLinks: saveLinks);
  }
}

extension SoftwareCardRecordQueryWhereSort
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QWhere> {
  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhere>
  anyCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'createdAt'),
      );
    });
  }
}

extension SoftwareCardRecordQueryWhere
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QWhereClause> {
  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  softwareIdEqualTo(String softwareId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'softwareId', value: [softwareId]),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  softwareIdNotEqualTo(String softwareId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'softwareId',
                lower: [],
                upper: [softwareId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'softwareId',
                lower: [softwareId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'softwareId',
                lower: [softwareId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'softwareId',
                lower: [],
                upper: [softwareId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  profileIdEqualTo(String profileId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'profileId', value: [profileId]),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  profileIdNotEqualTo(String profileId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  createdAtEqualTo(int createdAt) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'createdAt', value: [createdAt]),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  createdAtNotEqualTo(int createdAt) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'createdAt',
                lower: [],
                upper: [createdAt],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'createdAt',
                lower: [createdAt],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'createdAt',
                lower: [createdAt],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'createdAt',
                lower: [],
                upper: [createdAt],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  createdAtGreaterThan(int createdAt, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'createdAt',
          lower: [createdAt],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  createdAtLessThan(int createdAt, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'createdAt',
          lower: [],
          upper: [createdAt],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterWhereClause>
  createdAtBetween(
    int lowerCreatedAt,
    int upperCreatedAt, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'createdAt',
          lower: [lowerCreatedAt],
          includeLower: includeLower,
          upper: [upperCreatedAt],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension SoftwareCardRecordQueryFilter
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QFilterCondition> {
  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'configPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'configPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'configPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'configPaths',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'configPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'configPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'configPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'configPaths',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'configPaths', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsElementIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'configPaths', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'configPaths', length, true, length, true);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'configPaths', 0, true, 0, true);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'configPaths', 0, false, 999999, true);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'configPaths', 0, true, length, include);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'configPaths', length, include, 999999, true);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  configPathsLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'configPaths',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  createdAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'createdAt', value: value),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  createdAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  createdAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  createdAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'createdAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'dataPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'dataPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'dataPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'dataPaths',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'dataPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'dataPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'dataPaths',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'dataPaths',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'dataPaths', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsElementIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'dataPaths', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'dataPaths', length, true, length, true);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'dataPaths', 0, true, 0, true);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'dataPaths', 0, false, 999999, true);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'dataPaths', 0, true, length, include);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'dataPaths', length, include, 999999, true);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  dataPathsLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'dataPaths',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'endpointId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'endpointId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'endpointId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  endpointIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'endpointId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'host',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'host',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'host', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  hostIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'host', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'name',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'name',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'name',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'name', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  nameIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'name', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  portEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'port', value: value),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  portGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'port',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  portLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'port',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  portBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'port',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profileId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'profileId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  profileIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  revisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'revision', value: value),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  revisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'revision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  revisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'revision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  revisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'revision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'service'),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'service'),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'service',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'service',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'service',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'service',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'service',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'service',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'service',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'service',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'service', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  serviceIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'service', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'softwareId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'softwareId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'softwareId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  softwareIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'softwareId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'updateInstructions'),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'updateInstructions'),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'updateInstructions',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'updateInstructions',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'updateInstructions',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'updateInstructions',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'updateInstructions',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'updateInstructions',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'updateInstructions',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'updateInstructions',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'updateInstructions', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updateInstructionsIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'updateInstructions', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updatedAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'updatedAt', value: value),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updatedAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'updatedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updatedAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'updatedAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  updatedAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'updatedAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'username',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'username',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'username', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  usernameIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'username', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'version'),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'version'),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'version',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'version',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'version',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'version',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'version',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'version',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'version',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'version',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'version', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterFilterCondition>
  versionIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'version', value: ''),
      );
    });
  }
}

extension SoftwareCardRecordQueryObject
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QFilterCondition> {}

extension SoftwareCardRecordQueryLinks
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QFilterCondition> {}

extension SoftwareCardRecordQuerySortBy
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QSortBy> {
  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByEndpointId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByEndpointIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'host', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'host', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByPortDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'revision', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'revision', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByService() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'service', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByServiceDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'service', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortBySoftwareId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortBySoftwareIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByUpdateInstructions() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updateInstructions', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByUpdateInstructionsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updateInstructions', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByUpdatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAt', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByUpdatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAt', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByUsername() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByUsernameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByVersion() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'version', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  sortByVersionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'version', Sort.desc);
    });
  }
}

extension SoftwareCardRecordQuerySortThenBy
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QSortThenBy> {
  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByEndpointId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByEndpointIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'host', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'host', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'name', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByPortDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'revision', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'revision', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByService() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'service', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByServiceDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'service', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenBySoftwareId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenBySoftwareIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByUpdateInstructions() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updateInstructions', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByUpdateInstructionsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updateInstructions', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByUpdatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAt', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByUpdatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'updatedAt', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByUsername() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByUsernameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.desc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByVersion() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'version', Sort.asc);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QAfterSortBy>
  thenByVersionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'version', Sort.desc);
    });
  }
}

extension SoftwareCardRecordQueryWhereDistinct
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct> {
  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByConfigPaths() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'configPaths');
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'createdAt');
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByDataPaths() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'dataPaths');
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByEndpointId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'endpointId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByHost({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'host', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByName({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'name', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'port');
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByProfileId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profileId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'revision');
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByService({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'service', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctBySoftwareId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'softwareId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByUpdateInstructions({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'updateInstructions',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByUpdatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'updatedAt');
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByUsername({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'username', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QDistinct>
  distinctByVersion({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'version', caseSensitive: caseSensitive);
    });
  }
}

extension SoftwareCardRecordQueryProperty
    on QueryBuilder<SoftwareCardRecord, SoftwareCardRecord, QQueryProperty> {
  QueryBuilder<SoftwareCardRecord, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<SoftwareCardRecord, List<String>, QQueryOperations>
  configPathsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'configPaths');
    });
  }

  QueryBuilder<SoftwareCardRecord, int, QQueryOperations> createdAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'createdAt');
    });
  }

  QueryBuilder<SoftwareCardRecord, List<String>, QQueryOperations>
  dataPathsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'dataPaths');
    });
  }

  QueryBuilder<SoftwareCardRecord, String, QQueryOperations>
  endpointIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'endpointId');
    });
  }

  QueryBuilder<SoftwareCardRecord, String, QQueryOperations> hostProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'host');
    });
  }

  QueryBuilder<SoftwareCardRecord, String, QQueryOperations> nameProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'name');
    });
  }

  QueryBuilder<SoftwareCardRecord, int, QQueryOperations> portProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'port');
    });
  }

  QueryBuilder<SoftwareCardRecord, String, QQueryOperations>
  profileIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profileId');
    });
  }

  QueryBuilder<SoftwareCardRecord, int, QQueryOperations> revisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'revision');
    });
  }

  QueryBuilder<SoftwareCardRecord, String?, QQueryOperations>
  serviceProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'service');
    });
  }

  QueryBuilder<SoftwareCardRecord, String, QQueryOperations>
  softwareIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'softwareId');
    });
  }

  QueryBuilder<SoftwareCardRecord, String?, QQueryOperations>
  updateInstructionsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'updateInstructions');
    });
  }

  QueryBuilder<SoftwareCardRecord, int, QQueryOperations> updatedAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'updatedAt');
    });
  }

  QueryBuilder<SoftwareCardRecord, String, QQueryOperations>
  usernameProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'username');
    });
  }

  QueryBuilder<SoftwareCardRecord, String?, QQueryOperations>
  versionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'version');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetSoftwareEventRecordCollection on Isar {
  IsarCollection<SoftwareEventRecord> get softwareEventRecords =>
      this.collection();
}

const SoftwareEventRecordSchema = CollectionSchema(
  name: r'SoftwareEventRecord',
  id: -9032500009770399314,
  properties: {
    r'action': PropertySchema(id: 0, name: r'action', type: IsarType.string),
    r'actorKind': PropertySchema(
      id: 1,
      name: r'actorKind',
      type: IsarType.string,
    ),
    r'changedFields': PropertySchema(
      id: 2,
      name: r'changedFields',
      type: IsarType.stringList,
    ),
    r'clientId': PropertySchema(
      id: 3,
      name: r'clientId',
      type: IsarType.string,
    ),
    r'createdAt': PropertySchema(
      id: 4,
      name: r'createdAt',
      type: IsarType.long,
    ),
    r'endpointId': PropertySchema(
      id: 5,
      name: r'endpointId',
      type: IsarType.string,
    ),
    r'eventId': PropertySchema(id: 6, name: r'eventId', type: IsarType.string),
    r'host': PropertySchema(id: 7, name: r'host', type: IsarType.string),
    r'kind': PropertySchema(id: 8, name: r'kind', type: IsarType.string),
    r'outcome': PropertySchema(id: 9, name: r'outcome', type: IsarType.string),
    r'port': PropertySchema(id: 10, name: r'port', type: IsarType.long),
    r'profileId': PropertySchema(
      id: 11,
      name: r'profileId',
      type: IsarType.string,
    ),
    r'softwareId': PropertySchema(
      id: 12,
      name: r'softwareId',
      type: IsarType.string,
    ),
    r'softwareName': PropertySchema(
      id: 13,
      name: r'softwareName',
      type: IsarType.string,
    ),
    r'summary': PropertySchema(id: 14, name: r'summary', type: IsarType.string),
    r'username': PropertySchema(
      id: 15,
      name: r'username',
      type: IsarType.string,
    ),
  },

  estimateSize: _softwareEventRecordEstimateSize,
  serialize: _softwareEventRecordSerialize,
  deserialize: _softwareEventRecordDeserialize,
  deserializeProp: _softwareEventRecordDeserializeProp,
  idName: r'id',
  indexes: {
    r'eventId': IndexSchema(
      id: -2707901133518603130,
      name: r'eventId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'eventId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'profileId': IndexSchema(
      id: 6052971939042612300,
      name: r'profileId',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'profileId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'softwareId': IndexSchema(
      id: 3379527538188932991,
      name: r'softwareId',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'softwareId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
    r'createdAt': IndexSchema(
      id: -3433535483987302584,
      name: r'createdAt',
      unique: false,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'createdAt',
          type: IndexType.value,
          caseSensitive: false,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _softwareEventRecordGetId,
  getLinks: _softwareEventRecordGetLinks,
  attach: _softwareEventRecordAttach,
  version: '3.4.1',
);

int _softwareEventRecordEstimateSize(
  SoftwareEventRecord object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  {
    final value = object.action;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.actorKind.length * 3;
  bytesCount += 3 + object.changedFields.length * 3;
  {
    for (var i = 0; i < object.changedFields.length; i++) {
      final value = object.changedFields[i];
      bytesCount += value.length * 3;
    }
  }
  {
    final value = object.clientId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.endpointId.length * 3;
  bytesCount += 3 + object.eventId.length * 3;
  bytesCount += 3 + object.host.length * 3;
  bytesCount += 3 + object.kind.length * 3;
  {
    final value = object.outcome;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.profileId.length * 3;
  {
    final value = object.softwareId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.softwareName;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.summary.length * 3;
  bytesCount += 3 + object.username.length * 3;
  return bytesCount;
}

void _softwareEventRecordSerialize(
  SoftwareEventRecord object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.action);
  writer.writeString(offsets[1], object.actorKind);
  writer.writeStringList(offsets[2], object.changedFields);
  writer.writeString(offsets[3], object.clientId);
  writer.writeLong(offsets[4], object.createdAt);
  writer.writeString(offsets[5], object.endpointId);
  writer.writeString(offsets[6], object.eventId);
  writer.writeString(offsets[7], object.host);
  writer.writeString(offsets[8], object.kind);
  writer.writeString(offsets[9], object.outcome);
  writer.writeLong(offsets[10], object.port);
  writer.writeString(offsets[11], object.profileId);
  writer.writeString(offsets[12], object.softwareId);
  writer.writeString(offsets[13], object.softwareName);
  writer.writeString(offsets[14], object.summary);
  writer.writeString(offsets[15], object.username);
}

SoftwareEventRecord _softwareEventRecordDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = SoftwareEventRecord();
  object.action = reader.readStringOrNull(offsets[0]);
  object.actorKind = reader.readString(offsets[1]);
  object.changedFields = reader.readStringList(offsets[2]) ?? [];
  object.clientId = reader.readStringOrNull(offsets[3]);
  object.createdAt = reader.readLong(offsets[4]);
  object.endpointId = reader.readString(offsets[5]);
  object.eventId = reader.readString(offsets[6]);
  object.host = reader.readString(offsets[7]);
  object.id = id;
  object.kind = reader.readString(offsets[8]);
  object.outcome = reader.readStringOrNull(offsets[9]);
  object.port = reader.readLong(offsets[10]);
  object.profileId = reader.readString(offsets[11]);
  object.softwareId = reader.readStringOrNull(offsets[12]);
  object.softwareName = reader.readStringOrNull(offsets[13]);
  object.summary = reader.readString(offsets[14]);
  object.username = reader.readString(offsets[15]);
  return object;
}

P _softwareEventRecordDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readStringOrNull(offset)) as P;
    case 1:
      return (reader.readString(offset)) as P;
    case 2:
      return (reader.readStringList(offset) ?? []) as P;
    case 3:
      return (reader.readStringOrNull(offset)) as P;
    case 4:
      return (reader.readLong(offset)) as P;
    case 5:
      return (reader.readString(offset)) as P;
    case 6:
      return (reader.readString(offset)) as P;
    case 7:
      return (reader.readString(offset)) as P;
    case 8:
      return (reader.readString(offset)) as P;
    case 9:
      return (reader.readStringOrNull(offset)) as P;
    case 10:
      return (reader.readLong(offset)) as P;
    case 11:
      return (reader.readString(offset)) as P;
    case 12:
      return (reader.readStringOrNull(offset)) as P;
    case 13:
      return (reader.readStringOrNull(offset)) as P;
    case 14:
      return (reader.readString(offset)) as P;
    case 15:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _softwareEventRecordGetId(SoftwareEventRecord object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _softwareEventRecordGetLinks(
  SoftwareEventRecord object,
) {
  return [];
}

void _softwareEventRecordAttach(
  IsarCollection<dynamic> col,
  Id id,
  SoftwareEventRecord object,
) {
  object.id = id;
}

extension SoftwareEventRecordByIndex on IsarCollection<SoftwareEventRecord> {
  Future<SoftwareEventRecord?> getByEventId(String eventId) {
    return getByIndex(r'eventId', [eventId]);
  }

  SoftwareEventRecord? getByEventIdSync(String eventId) {
    return getByIndexSync(r'eventId', [eventId]);
  }

  Future<bool> deleteByEventId(String eventId) {
    return deleteByIndex(r'eventId', [eventId]);
  }

  bool deleteByEventIdSync(String eventId) {
    return deleteByIndexSync(r'eventId', [eventId]);
  }

  Future<List<SoftwareEventRecord?>> getAllByEventId(
    List<String> eventIdValues,
  ) {
    final values = eventIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'eventId', values);
  }

  List<SoftwareEventRecord?> getAllByEventIdSync(List<String> eventIdValues) {
    final values = eventIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'eventId', values);
  }

  Future<int> deleteAllByEventId(List<String> eventIdValues) {
    final values = eventIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'eventId', values);
  }

  int deleteAllByEventIdSync(List<String> eventIdValues) {
    final values = eventIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'eventId', values);
  }

  Future<Id> putByEventId(SoftwareEventRecord object) {
    return putByIndex(r'eventId', object);
  }

  Id putByEventIdSync(SoftwareEventRecord object, {bool saveLinks = true}) {
    return putByIndexSync(r'eventId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByEventId(List<SoftwareEventRecord> objects) {
    return putAllByIndex(r'eventId', objects);
  }

  List<Id> putAllByEventIdSync(
    List<SoftwareEventRecord> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'eventId', objects, saveLinks: saveLinks);
  }
}

extension SoftwareEventRecordQueryWhereSort
    on QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QWhere> {
  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhere>
  anyCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        const IndexWhereClause.any(indexName: r'createdAt'),
      );
    });
  }
}

extension SoftwareEventRecordQueryWhere
    on QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QWhereClause> {
  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  eventIdEqualTo(String eventId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'eventId', value: [eventId]),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  eventIdNotEqualTo(String eventId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'eventId',
                lower: [],
                upper: [eventId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'eventId',
                lower: [eventId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'eventId',
                lower: [eventId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'eventId',
                lower: [],
                upper: [eventId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  profileIdEqualTo(String profileId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'profileId', value: [profileId]),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  profileIdNotEqualTo(String profileId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [profileId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'profileId',
                lower: [],
                upper: [profileId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  softwareIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'softwareId', value: [null]),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  softwareIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'softwareId',
          lower: [null],
          includeLower: false,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  softwareIdEqualTo(String? softwareId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'softwareId', value: [softwareId]),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  softwareIdNotEqualTo(String? softwareId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'softwareId',
                lower: [],
                upper: [softwareId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'softwareId',
                lower: [softwareId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'softwareId',
                lower: [softwareId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'softwareId',
                lower: [],
                upper: [softwareId],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  createdAtEqualTo(int createdAt) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'createdAt', value: [createdAt]),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  createdAtNotEqualTo(int createdAt) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'createdAt',
                lower: [],
                upper: [createdAt],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'createdAt',
                lower: [createdAt],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'createdAt',
                lower: [createdAt],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'createdAt',
                lower: [],
                upper: [createdAt],
                includeUpper: false,
              ),
            );
      }
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  createdAtGreaterThan(int createdAt, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'createdAt',
          lower: [createdAt],
          includeLower: include,
          upper: [],
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  createdAtLessThan(int createdAt, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'createdAt',
          lower: [],
          upper: [createdAt],
          includeUpper: include,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterWhereClause>
  createdAtBetween(
    int lowerCreatedAt,
    int upperCreatedAt, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.between(
          indexName: r'createdAt',
          lower: [lowerCreatedAt],
          includeLower: includeLower,
          upper: [upperCreatedAt],
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension SoftwareEventRecordQueryFilter
    on
        QueryBuilder<
          SoftwareEventRecord,
          SoftwareEventRecord,
          QFilterCondition
        > {
  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'action'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'action'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'action',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'action',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'action',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'action',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'action',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'action',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'action',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'action',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'action', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actionIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'action', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'actorKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'actorKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'actorKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'actorKind',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'actorKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'actorKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'actorKind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'actorKind',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'actorKind', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  actorKindIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'actorKind', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'changedFields',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'changedFields',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'changedFields',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'changedFields',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'changedFields',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'changedFields',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'changedFields',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'changedFields',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'changedFields', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsElementIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'changedFields', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'changedFields', length, true, length, true);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'changedFields', 0, true, 0, true);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'changedFields', 0, false, 999999, true);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'changedFields', 0, true, length, include);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'changedFields', length, include, 999999, true);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  changedFieldsLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'changedFields',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'clientId'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'clientId'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'clientId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'clientId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'clientId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'clientId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  clientIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'clientId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  createdAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'createdAt', value: value),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  createdAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  createdAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  createdAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'createdAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'endpointId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'endpointId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'endpointId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'endpointId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  endpointIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'endpointId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'eventId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'eventId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'eventId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'eventId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'eventId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'eventId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'eventId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'eventId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'eventId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  eventIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'eventId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'host',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'host',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'host',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'host', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  hostIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'host', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'kind',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'kind',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'kind',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'kind', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  kindIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'kind', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'outcome'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'outcome'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'outcome',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'outcome',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'outcome',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'outcome',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'outcome',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'outcome',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'outcome',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'outcome',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'outcome', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  outcomeIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'outcome', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  portEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'port', value: value),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  portGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'port',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  portLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'port',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  portBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'port',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'profileId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'profileId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'profileId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  profileIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'profileId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'softwareId'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'softwareId'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'softwareId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'softwareId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'softwareId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'softwareId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'softwareId', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'softwareName'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'softwareName'),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'softwareName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'softwareName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'softwareName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'softwareName',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'softwareName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'softwareName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'softwareName',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'softwareName',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'softwareName', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  softwareNameIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'softwareName', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'summary',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'summary',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'summary',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'summary',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'summary',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'summary',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'summary',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'summary',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'summary', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  summaryIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'summary', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'username',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'username',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'username',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'username', value: ''),
      );
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterFilterCondition>
  usernameIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'username', value: ''),
      );
    });
  }
}

extension SoftwareEventRecordQueryObject
    on
        QueryBuilder<
          SoftwareEventRecord,
          SoftwareEventRecord,
          QFilterCondition
        > {}

extension SoftwareEventRecordQueryLinks
    on
        QueryBuilder<
          SoftwareEventRecord,
          SoftwareEventRecord,
          QFilterCondition
        > {}

extension SoftwareEventRecordQuerySortBy
    on QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QSortBy> {
  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByAction() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'action', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByActionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'action', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByActorKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'actorKind', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByActorKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'actorKind', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByClientId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByClientIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByEndpointId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByEndpointIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByEventId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'eventId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByEventIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'eventId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'host', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'host', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByOutcome() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'outcome', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByOutcomeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'outcome', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByPortDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortBySoftwareId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortBySoftwareIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortBySoftwareName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareName', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortBySoftwareNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareName', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortBySummary() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'summary', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortBySummaryDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'summary', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByUsername() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  sortByUsernameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.desc);
    });
  }
}

extension SoftwareEventRecordQuerySortThenBy
    on QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QSortThenBy> {
  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByAction() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'action', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByActionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'action', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByActorKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'actorKind', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByActorKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'actorKind', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByClientId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByClientIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'clientId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByEndpointId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByEndpointIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endpointId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByEventId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'eventId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByEventIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'eventId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByHost() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'host', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByHostDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'host', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByKind() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByKindDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'kind', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByOutcome() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'outcome', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByOutcomeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'outcome', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByPortDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'port', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByProfileId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByProfileIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'profileId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenBySoftwareId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareId', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenBySoftwareIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareId', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenBySoftwareName() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareName', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenBySoftwareNameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'softwareName', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenBySummary() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'summary', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenBySummaryDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'summary', Sort.desc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByUsername() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.asc);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QAfterSortBy>
  thenByUsernameDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'username', Sort.desc);
    });
  }
}

extension SoftwareEventRecordQueryWhereDistinct
    on QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct> {
  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByAction({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'action', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByActorKind({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'actorKind', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByChangedFields() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'changedFields');
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByClientId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'clientId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'createdAt');
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByEndpointId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'endpointId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByEventId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'eventId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByHost({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'host', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByKind({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'kind', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByOutcome({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'outcome', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByPort() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'port');
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByProfileId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'profileId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctBySoftwareId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'softwareId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctBySoftwareName({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'softwareName', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctBySummary({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'summary', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QDistinct>
  distinctByUsername({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'username', caseSensitive: caseSensitive);
    });
  }
}

extension SoftwareEventRecordQueryProperty
    on QueryBuilder<SoftwareEventRecord, SoftwareEventRecord, QQueryProperty> {
  QueryBuilder<SoftwareEventRecord, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<SoftwareEventRecord, String?, QQueryOperations>
  actionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'action');
    });
  }

  QueryBuilder<SoftwareEventRecord, String, QQueryOperations>
  actorKindProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'actorKind');
    });
  }

  QueryBuilder<SoftwareEventRecord, List<String>, QQueryOperations>
  changedFieldsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'changedFields');
    });
  }

  QueryBuilder<SoftwareEventRecord, String?, QQueryOperations>
  clientIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'clientId');
    });
  }

  QueryBuilder<SoftwareEventRecord, int, QQueryOperations> createdAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'createdAt');
    });
  }

  QueryBuilder<SoftwareEventRecord, String, QQueryOperations>
  endpointIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'endpointId');
    });
  }

  QueryBuilder<SoftwareEventRecord, String, QQueryOperations>
  eventIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'eventId');
    });
  }

  QueryBuilder<SoftwareEventRecord, String, QQueryOperations> hostProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'host');
    });
  }

  QueryBuilder<SoftwareEventRecord, String, QQueryOperations> kindProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'kind');
    });
  }

  QueryBuilder<SoftwareEventRecord, String?, QQueryOperations>
  outcomeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'outcome');
    });
  }

  QueryBuilder<SoftwareEventRecord, int, QQueryOperations> portProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'port');
    });
  }

  QueryBuilder<SoftwareEventRecord, String, QQueryOperations>
  profileIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'profileId');
    });
  }

  QueryBuilder<SoftwareEventRecord, String?, QQueryOperations>
  softwareIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'softwareId');
    });
  }

  QueryBuilder<SoftwareEventRecord, String?, QQueryOperations>
  softwareNameProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'softwareName');
    });
  }

  QueryBuilder<SoftwareEventRecord, String, QQueryOperations>
  summaryProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'summary');
    });
  }

  QueryBuilder<SoftwareEventRecord, String, QQueryOperations>
  usernameProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'username');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetSyncStateRecordCollection on Isar {
  IsarCollection<SyncStateRecord> get syncStateRecords => this.collection();
}

const SyncStateRecordSchema = CollectionSchema(
  name: r'SyncStateRecord',
  id: 933615554399557578,
  properties: {
    r'accountId': PropertySchema(
      id: 0,
      name: r'accountId',
      type: IsarType.string,
    ),
    r'ackGeneration': PropertySchema(
      id: 1,
      name: r'ackGeneration',
      type: IsarType.long,
    ),
    r'baseRevision': PropertySchema(
      id: 2,
      name: r'baseRevision',
      type: IsarType.long,
    ),
    r'baseRootId': PropertySchema(
      id: 3,
      name: r'baseRootId',
      type: IsarType.string,
    ),
    r'candidateRootId': PropertySchema(
      id: 4,
      name: r'candidateRootId',
      type: IsarType.string,
    ),
    r'conflictLocalId': PropertySchema(
      id: 5,
      name: r'conflictLocalId',
      type: IsarType.string,
    ),
    r'conflictRemoteId': PropertySchema(
      id: 6,
      name: r'conflictRemoteId',
      type: IsarType.string,
    ),
    r'deviceId': PropertySchema(
      id: 7,
      name: r'deviceId',
      type: IsarType.string,
    ),
    r'enabled': PropertySchema(id: 8, name: r'enabled', type: IsarType.bool),
    r'errorCode': PropertySchema(
      id: 9,
      name: r'errorCode',
      type: IsarType.string,
    ),
    r'identityGeneration': PropertySchema(
      id: 10,
      name: r'identityGeneration',
      type: IsarType.long,
    ),
    r'lastSuccessUtc': PropertySchema(
      id: 11,
      name: r'lastSuccessUtc',
      type: IsarType.long,
    ),
    r'pendingCommitId': PropertySchema(
      id: 12,
      name: r'pendingCommitId',
      type: IsarType.string,
    ),
    r'pendingRootId': PropertySchema(
      id: 13,
      name: r'pendingRootId',
      type: IsarType.string,
    ),
    r'pendingUploadDeviceId': PropertySchema(
      id: 14,
      name: r'pendingUploadDeviceId',
      type: IsarType.string,
    ),
    r'pendingUploadId': PropertySchema(
      id: 15,
      name: r'pendingUploadId',
      type: IsarType.string,
    ),
    r'pendingUploadRetiring': PropertySchema(
      id: 16,
      name: r'pendingUploadRetiring',
      type: IsarType.bool,
    ),
    r'serviceOrigin': PropertySchema(
      id: 17,
      name: r'serviceOrigin',
      type: IsarType.string,
    ),
    r'syncGeneration': PropertySchema(
      id: 18,
      name: r'syncGeneration',
      type: IsarType.long,
    ),
    r'vaultId': PropertySchema(id: 19, name: r'vaultId', type: IsarType.string),
  },

  estimateSize: _syncStateRecordEstimateSize,
  serialize: _syncStateRecordSerialize,
  deserialize: _syncStateRecordDeserialize,
  deserializeProp: _syncStateRecordDeserializeProp,
  idName: r'id',
  indexes: {},
  links: {},
  embeddedSchemas: {},

  getId: _syncStateRecordGetId,
  getLinks: _syncStateRecordGetLinks,
  attach: _syncStateRecordAttach,
  version: '3.4.1',
);

int _syncStateRecordEstimateSize(
  SyncStateRecord object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  {
    final value = object.accountId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.baseRootId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.candidateRootId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.conflictLocalId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.conflictRemoteId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.deviceId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.errorCode;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.pendingCommitId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.pendingRootId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.pendingUploadDeviceId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.pendingUploadId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.serviceOrigin;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  {
    final value = object.vaultId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  return bytesCount;
}

void _syncStateRecordSerialize(
  SyncStateRecord object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.accountId);
  writer.writeLong(offsets[1], object.ackGeneration);
  writer.writeLong(offsets[2], object.baseRevision);
  writer.writeString(offsets[3], object.baseRootId);
  writer.writeString(offsets[4], object.candidateRootId);
  writer.writeString(offsets[5], object.conflictLocalId);
  writer.writeString(offsets[6], object.conflictRemoteId);
  writer.writeString(offsets[7], object.deviceId);
  writer.writeBool(offsets[8], object.enabled);
  writer.writeString(offsets[9], object.errorCode);
  writer.writeLong(offsets[10], object.identityGeneration);
  writer.writeLong(offsets[11], object.lastSuccessUtc);
  writer.writeString(offsets[12], object.pendingCommitId);
  writer.writeString(offsets[13], object.pendingRootId);
  writer.writeString(offsets[14], object.pendingUploadDeviceId);
  writer.writeString(offsets[15], object.pendingUploadId);
  writer.writeBool(offsets[16], object.pendingUploadRetiring);
  writer.writeString(offsets[17], object.serviceOrigin);
  writer.writeLong(offsets[18], object.syncGeneration);
  writer.writeString(offsets[19], object.vaultId);
}

SyncStateRecord _syncStateRecordDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = SyncStateRecord();
  object.accountId = reader.readStringOrNull(offsets[0]);
  object.ackGeneration = reader.readLong(offsets[1]);
  object.baseRevision = reader.readLong(offsets[2]);
  object.baseRootId = reader.readStringOrNull(offsets[3]);
  object.candidateRootId = reader.readStringOrNull(offsets[4]);
  object.conflictLocalId = reader.readStringOrNull(offsets[5]);
  object.conflictRemoteId = reader.readStringOrNull(offsets[6]);
  object.deviceId = reader.readStringOrNull(offsets[7]);
  object.enabled = reader.readBool(offsets[8]);
  object.errorCode = reader.readStringOrNull(offsets[9]);
  object.id = id;
  object.identityGeneration = reader.readLong(offsets[10]);
  object.lastSuccessUtc = reader.readLongOrNull(offsets[11]);
  object.pendingCommitId = reader.readStringOrNull(offsets[12]);
  object.pendingRootId = reader.readStringOrNull(offsets[13]);
  object.pendingUploadDeviceId = reader.readStringOrNull(offsets[14]);
  object.pendingUploadId = reader.readStringOrNull(offsets[15]);
  object.pendingUploadRetiring = reader.readBool(offsets[16]);
  object.serviceOrigin = reader.readStringOrNull(offsets[17]);
  object.syncGeneration = reader.readLong(offsets[18]);
  object.vaultId = reader.readStringOrNull(offsets[19]);
  return object;
}

P _syncStateRecordDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readStringOrNull(offset)) as P;
    case 1:
      return (reader.readLong(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readStringOrNull(offset)) as P;
    case 4:
      return (reader.readStringOrNull(offset)) as P;
    case 5:
      return (reader.readStringOrNull(offset)) as P;
    case 6:
      return (reader.readStringOrNull(offset)) as P;
    case 7:
      return (reader.readStringOrNull(offset)) as P;
    case 8:
      return (reader.readBool(offset)) as P;
    case 9:
      return (reader.readStringOrNull(offset)) as P;
    case 10:
      return (reader.readLong(offset)) as P;
    case 11:
      return (reader.readLongOrNull(offset)) as P;
    case 12:
      return (reader.readStringOrNull(offset)) as P;
    case 13:
      return (reader.readStringOrNull(offset)) as P;
    case 14:
      return (reader.readStringOrNull(offset)) as P;
    case 15:
      return (reader.readStringOrNull(offset)) as P;
    case 16:
      return (reader.readBool(offset)) as P;
    case 17:
      return (reader.readStringOrNull(offset)) as P;
    case 18:
      return (reader.readLong(offset)) as P;
    case 19:
      return (reader.readStringOrNull(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _syncStateRecordGetId(SyncStateRecord object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _syncStateRecordGetLinks(SyncStateRecord object) {
  return [];
}

void _syncStateRecordAttach(
  IsarCollection<dynamic> col,
  Id id,
  SyncStateRecord object,
) {
  object.id = id;
}

extension SyncStateRecordQueryWhereSort
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QWhere> {
  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension SyncStateRecordQueryWhere
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QWhereClause> {
  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterWhereClause> idEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterWhereClause>
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension SyncStateRecordQueryFilter
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QFilterCondition> {
  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'accountId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'accountId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'accountId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'accountId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'accountId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  accountIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'accountId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  ackGenerationEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'ackGeneration', value: value),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  ackGenerationGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'ackGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  ackGenerationLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'ackGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  ackGenerationBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'ackGeneration',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'baseRevision', value: value),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'baseRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'baseRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'baseRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'baseRootId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'baseRootId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'baseRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'baseRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'baseRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'baseRootId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'baseRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'baseRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'baseRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'baseRootId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'baseRootId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  baseRootIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'baseRootId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'candidateRootId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'candidateRootId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'candidateRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'candidateRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'candidateRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'candidateRootId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'candidateRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'candidateRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'candidateRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'candidateRootId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'candidateRootId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  candidateRootIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'candidateRootId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'conflictLocalId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'conflictLocalId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'conflictLocalId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'conflictLocalId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'conflictLocalId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'conflictLocalId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'conflictLocalId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'conflictLocalId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'conflictLocalId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'conflictLocalId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'conflictLocalId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictLocalIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'conflictLocalId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'conflictRemoteId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'conflictRemoteId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'conflictRemoteId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'conflictRemoteId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'conflictRemoteId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'conflictRemoteId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'conflictRemoteId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'conflictRemoteId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'conflictRemoteId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'conflictRemoteId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'conflictRemoteId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  conflictRemoteIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'conflictRemoteId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'deviceId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'deviceId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'deviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'deviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'deviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'deviceId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'deviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'deviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'deviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'deviceId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'deviceId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  deviceIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'deviceId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  enabledEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'enabled', value: value),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'errorCode'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'errorCode'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'errorCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'errorCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'errorCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'errorCode',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'errorCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'errorCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'errorCode',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'errorCode',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'errorCode', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  errorCodeIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'errorCode', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  identityGenerationEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'identityGeneration', value: value),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  identityGenerationGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'identityGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  identityGenerationLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'identityGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  identityGenerationBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'identityGeneration',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  lastSuccessUtcIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'lastSuccessUtc'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  lastSuccessUtcIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'lastSuccessUtc'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  lastSuccessUtcEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'lastSuccessUtc', value: value),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  lastSuccessUtcGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'lastSuccessUtc',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  lastSuccessUtcLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'lastSuccessUtc',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  lastSuccessUtcBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'lastSuccessUtc',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'pendingCommitId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'pendingCommitId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'pendingCommitId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'pendingCommitId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'pendingCommitId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'pendingCommitId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'pendingCommitId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'pendingCommitId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'pendingCommitId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'pendingCommitId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'pendingCommitId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingCommitIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'pendingCommitId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'pendingRootId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'pendingRootId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'pendingRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'pendingRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'pendingRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'pendingRootId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'pendingRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'pendingRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'pendingRootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'pendingRootId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'pendingRootId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingRootIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'pendingRootId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'pendingUploadDeviceId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'pendingUploadDeviceId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'pendingUploadDeviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'pendingUploadDeviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'pendingUploadDeviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'pendingUploadDeviceId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'pendingUploadDeviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'pendingUploadDeviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'pendingUploadDeviceId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'pendingUploadDeviceId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'pendingUploadDeviceId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadDeviceIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          property: r'pendingUploadDeviceId',
          value: '',
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'pendingUploadId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'pendingUploadId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'pendingUploadId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'pendingUploadId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'pendingUploadId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'pendingUploadId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'pendingUploadId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'pendingUploadId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'pendingUploadId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'pendingUploadId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'pendingUploadId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'pendingUploadId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  pendingUploadRetiringEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'pendingUploadRetiring',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'serviceOrigin'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'serviceOrigin'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'serviceOrigin',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'serviceOrigin',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'serviceOrigin', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  serviceOriginIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'serviceOrigin', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  syncGenerationEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'syncGeneration', value: value),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  syncGenerationGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'syncGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  syncGenerationLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'syncGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  syncGenerationBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'syncGeneration',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'vaultId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'vaultId'),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'vaultId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'vaultId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'vaultId', value: ''),
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterFilterCondition>
  vaultIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'vaultId', value: ''),
      );
    });
  }
}

extension SyncStateRecordQueryObject
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QFilterCondition> {}

extension SyncStateRecordQueryLinks
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QFilterCondition> {}

extension SyncStateRecordQuerySortBy
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QSortBy> {
  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByAccountId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByAccountIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByAckGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ackGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByAckGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ackGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByBaseRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'baseRevision', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByBaseRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'baseRevision', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByBaseRootId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'baseRootId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByBaseRootIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'baseRootId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByCandidateRootId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'candidateRootId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByCandidateRootIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'candidateRootId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByConflictLocalId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'conflictLocalId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByConflictLocalIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'conflictLocalId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByConflictRemoteId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'conflictRemoteId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByConflictRemoteIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'conflictRemoteId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByDeviceId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'deviceId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByDeviceIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'deviceId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy> sortByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByErrorCode() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'errorCode', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByErrorCodeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'errorCode', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByIdentityGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'identityGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByIdentityGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'identityGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByLastSuccessUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSuccessUtc', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByLastSuccessUtcDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSuccessUtc', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingCommitId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingCommitId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingCommitIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingCommitId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingRootId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingRootId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingRootIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingRootId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingUploadDeviceId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadDeviceId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingUploadDeviceIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadDeviceId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingUploadId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingUploadIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingUploadRetiring() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadRetiring', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByPendingUploadRetiringDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadRetiring', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByServiceOrigin() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByServiceOriginDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortBySyncGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortBySyncGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy> sortByVaultId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  sortByVaultIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.desc);
    });
  }
}

extension SyncStateRecordQuerySortThenBy
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QSortThenBy> {
  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByAccountId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByAccountIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByAckGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ackGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByAckGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'ackGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByBaseRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'baseRevision', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByBaseRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'baseRevision', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByBaseRootId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'baseRootId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByBaseRootIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'baseRootId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByCandidateRootId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'candidateRootId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByCandidateRootIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'candidateRootId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByConflictLocalId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'conflictLocalId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByConflictLocalIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'conflictLocalId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByConflictRemoteId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'conflictRemoteId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByConflictRemoteIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'conflictRemoteId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByDeviceId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'deviceId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByDeviceIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'deviceId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy> thenByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByErrorCode() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'errorCode', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByErrorCodeDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'errorCode', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByIdentityGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'identityGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByIdentityGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'identityGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByLastSuccessUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSuccessUtc', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByLastSuccessUtcDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'lastSuccessUtc', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingCommitId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingCommitId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingCommitIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingCommitId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingRootId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingRootId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingRootIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingRootId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingUploadDeviceId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadDeviceId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingUploadDeviceIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadDeviceId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingUploadId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingUploadIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadId', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingUploadRetiring() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadRetiring', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByPendingUploadRetiringDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'pendingUploadRetiring', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByServiceOrigin() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByServiceOriginDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenBySyncGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenBySyncGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'syncGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy> thenByVaultId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.asc);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QAfterSortBy>
  thenByVaultIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.desc);
    });
  }
}

extension SyncStateRecordQueryWhereDistinct
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct> {
  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByAccountId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'accountId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByAckGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'ackGeneration');
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByBaseRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'baseRevision');
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByBaseRootId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'baseRootId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByCandidateRootId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'candidateRootId',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByConflictLocalId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'conflictLocalId',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByConflictRemoteId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'conflictRemoteId',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct> distinctByDeviceId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'deviceId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'enabled');
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByErrorCode({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'errorCode', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByIdentityGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'identityGeneration');
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByLastSuccessUtc() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'lastSuccessUtc');
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByPendingCommitId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'pendingCommitId',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByPendingRootId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'pendingRootId',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByPendingUploadDeviceId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'pendingUploadDeviceId',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByPendingUploadId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'pendingUploadId',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByPendingUploadRetiring() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'pendingUploadRetiring');
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctByServiceOrigin({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'serviceOrigin',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct>
  distinctBySyncGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'syncGeneration');
    });
  }

  QueryBuilder<SyncStateRecord, SyncStateRecord, QDistinct> distinctByVaultId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'vaultId', caseSensitive: caseSensitive);
    });
  }
}

extension SyncStateRecordQueryProperty
    on QueryBuilder<SyncStateRecord, SyncStateRecord, QQueryProperty> {
  QueryBuilder<SyncStateRecord, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations> accountIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'accountId');
    });
  }

  QueryBuilder<SyncStateRecord, int, QQueryOperations> ackGenerationProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'ackGeneration');
    });
  }

  QueryBuilder<SyncStateRecord, int, QQueryOperations> baseRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'baseRevision');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  baseRootIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'baseRootId');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  candidateRootIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'candidateRootId');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  conflictLocalIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'conflictLocalId');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  conflictRemoteIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'conflictRemoteId');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations> deviceIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'deviceId');
    });
  }

  QueryBuilder<SyncStateRecord, bool, QQueryOperations> enabledProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'enabled');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations> errorCodeProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'errorCode');
    });
  }

  QueryBuilder<SyncStateRecord, int, QQueryOperations>
  identityGenerationProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'identityGeneration');
    });
  }

  QueryBuilder<SyncStateRecord, int?, QQueryOperations>
  lastSuccessUtcProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'lastSuccessUtc');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  pendingCommitIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'pendingCommitId');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  pendingRootIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'pendingRootId');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  pendingUploadDeviceIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'pendingUploadDeviceId');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  pendingUploadIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'pendingUploadId');
    });
  }

  QueryBuilder<SyncStateRecord, bool, QQueryOperations>
  pendingUploadRetiringProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'pendingUploadRetiring');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations>
  serviceOriginProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'serviceOrigin');
    });
  }

  QueryBuilder<SyncStateRecord, int, QQueryOperations>
  syncGenerationProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'syncGeneration');
    });
  }

  QueryBuilder<SyncStateRecord, String?, QQueryOperations> vaultIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'vaultId');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetSyncRootRecordCollection on Isar {
  IsarCollection<SyncRootRecord> get syncRootRecords => this.collection();
}

const SyncRootRecordSchema = CollectionSchema(
  name: r'SyncRootRecord',
  id: 1698347604936791400,
  properties: {
    r'accountId': PropertySchema(
      id: 0,
      name: r'accountId',
      type: IsarType.string,
    ),
    r'createdAt': PropertySchema(
      id: 1,
      name: r'createdAt',
      type: IsarType.long,
    ),
    r'manifestCiphertext': PropertySchema(
      id: 2,
      name: r'manifestCiphertext',
      type: IsarType.byteList,
    ),
    r'manifestLength': PropertySchema(
      id: 3,
      name: r'manifestLength',
      type: IsarType.long,
    ),
    r'objectHashes': PropertySchema(
      id: 4,
      name: r'objectHashes',
      type: IsarType.stringList,
    ),
    r'objectLengths': PropertySchema(
      id: 5,
      name: r'objectLengths',
      type: IsarType.longList,
    ),
    r'remoteRevision': PropertySchema(
      id: 6,
      name: r'remoteRevision',
      type: IsarType.long,
    ),
    r'role': PropertySchema(id: 7, name: r'role', type: IsarType.string),
    r'rootId': PropertySchema(id: 8, name: r'rootId', type: IsarType.string),
    r'serviceOrigin': PropertySchema(
      id: 9,
      name: r'serviceOrigin',
      type: IsarType.string,
    ),
    r'snapshotId': PropertySchema(
      id: 10,
      name: r'snapshotId',
      type: IsarType.string,
    ),
    r'sourceGeneration': PropertySchema(
      id: 11,
      name: r'sourceGeneration',
      type: IsarType.long,
    ),
    r'vaultId': PropertySchema(id: 12, name: r'vaultId', type: IsarType.string),
  },

  estimateSize: _syncRootRecordEstimateSize,
  serialize: _syncRootRecordSerialize,
  deserialize: _syncRootRecordDeserialize,
  deserializeProp: _syncRootRecordDeserializeProp,
  idName: r'id',
  indexes: {
    r'rootId': IndexSchema(
      id: 5087693435549841488,
      name: r'rootId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'rootId',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _syncRootRecordGetId,
  getLinks: _syncRootRecordGetLinks,
  attach: _syncRootRecordAttach,
  version: '3.4.1',
);

int _syncRootRecordEstimateSize(
  SyncRootRecord object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.accountId.length * 3;
  bytesCount += 3 + object.manifestCiphertext.length;
  bytesCount += 3 + object.objectHashes.length * 3;
  {
    for (var i = 0; i < object.objectHashes.length; i++) {
      final value = object.objectHashes[i];
      bytesCount += value.length * 3;
    }
  }
  bytesCount += 3 + object.objectLengths.length * 8;
  bytesCount += 3 + object.role.length * 3;
  bytesCount += 3 + object.rootId.length * 3;
  bytesCount += 3 + object.serviceOrigin.length * 3;
  bytesCount += 3 + object.snapshotId.length * 3;
  bytesCount += 3 + object.vaultId.length * 3;
  return bytesCount;
}

void _syncRootRecordSerialize(
  SyncRootRecord object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.accountId);
  writer.writeLong(offsets[1], object.createdAt);
  writer.writeByteList(offsets[2], object.manifestCiphertext);
  writer.writeLong(offsets[3], object.manifestLength);
  writer.writeStringList(offsets[4], object.objectHashes);
  writer.writeLongList(offsets[5], object.objectLengths);
  writer.writeLong(offsets[6], object.remoteRevision);
  writer.writeString(offsets[7], object.role);
  writer.writeString(offsets[8], object.rootId);
  writer.writeString(offsets[9], object.serviceOrigin);
  writer.writeString(offsets[10], object.snapshotId);
  writer.writeLong(offsets[11], object.sourceGeneration);
  writer.writeString(offsets[12], object.vaultId);
}

SyncRootRecord _syncRootRecordDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = SyncRootRecord();
  object.accountId = reader.readString(offsets[0]);
  object.createdAt = reader.readLong(offsets[1]);
  object.id = id;
  object.manifestCiphertext = reader.readByteList(offsets[2]) ?? [];
  object.manifestLength = reader.readLong(offsets[3]);
  object.objectHashes = reader.readStringList(offsets[4]) ?? [];
  object.objectLengths = reader.readLongList(offsets[5]) ?? [];
  object.remoteRevision = reader.readLong(offsets[6]);
  object.role = reader.readString(offsets[7]);
  object.rootId = reader.readString(offsets[8]);
  object.serviceOrigin = reader.readString(offsets[9]);
  object.snapshotId = reader.readString(offsets[10]);
  object.sourceGeneration = reader.readLong(offsets[11]);
  object.vaultId = reader.readString(offsets[12]);
  return object;
}

P _syncRootRecordDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readString(offset)) as P;
    case 1:
      return (reader.readLong(offset)) as P;
    case 2:
      return (reader.readByteList(offset) ?? []) as P;
    case 3:
      return (reader.readLong(offset)) as P;
    case 4:
      return (reader.readStringList(offset) ?? []) as P;
    case 5:
      return (reader.readLongList(offset) ?? []) as P;
    case 6:
      return (reader.readLong(offset)) as P;
    case 7:
      return (reader.readString(offset)) as P;
    case 8:
      return (reader.readString(offset)) as P;
    case 9:
      return (reader.readString(offset)) as P;
    case 10:
      return (reader.readString(offset)) as P;
    case 11:
      return (reader.readLong(offset)) as P;
    case 12:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _syncRootRecordGetId(SyncRootRecord object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _syncRootRecordGetLinks(SyncRootRecord object) {
  return [];
}

void _syncRootRecordAttach(
  IsarCollection<dynamic> col,
  Id id,
  SyncRootRecord object,
) {
  object.id = id;
}

extension SyncRootRecordByIndex on IsarCollection<SyncRootRecord> {
  Future<SyncRootRecord?> getByRootId(String rootId) {
    return getByIndex(r'rootId', [rootId]);
  }

  SyncRootRecord? getByRootIdSync(String rootId) {
    return getByIndexSync(r'rootId', [rootId]);
  }

  Future<bool> deleteByRootId(String rootId) {
    return deleteByIndex(r'rootId', [rootId]);
  }

  bool deleteByRootIdSync(String rootId) {
    return deleteByIndexSync(r'rootId', [rootId]);
  }

  Future<List<SyncRootRecord?>> getAllByRootId(List<String> rootIdValues) {
    final values = rootIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'rootId', values);
  }

  List<SyncRootRecord?> getAllByRootIdSync(List<String> rootIdValues) {
    final values = rootIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'rootId', values);
  }

  Future<int> deleteAllByRootId(List<String> rootIdValues) {
    final values = rootIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'rootId', values);
  }

  int deleteAllByRootIdSync(List<String> rootIdValues) {
    final values = rootIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'rootId', values);
  }

  Future<Id> putByRootId(SyncRootRecord object) {
    return putByIndex(r'rootId', object);
  }

  Id putByRootIdSync(SyncRootRecord object, {bool saveLinks = true}) {
    return putByIndexSync(r'rootId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByRootId(List<SyncRootRecord> objects) {
    return putAllByIndex(r'rootId', objects);
  }

  List<Id> putAllByRootIdSync(
    List<SyncRootRecord> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'rootId', objects, saveLinks: saveLinks);
  }
}

extension SyncRootRecordQueryWhereSort
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QWhere> {
  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension SyncRootRecordQueryWhere
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QWhereClause> {
  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterWhereClause> idEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterWhereClause> idNotEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterWhereClause> idGreaterThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterWhereClause> idLessThan(
    Id id, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterWhereClause> rootIdEqualTo(
    String rootId,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'rootId', value: [rootId]),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterWhereClause>
  rootIdNotEqualTo(String rootId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'rootId',
                lower: [],
                upper: [rootId],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'rootId',
                lower: [rootId],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'rootId',
                lower: [rootId],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'rootId',
                lower: [],
                upper: [rootId],
                includeUpper: false,
              ),
            );
      }
    });
  }
}

extension SyncRootRecordQueryFilter
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QFilterCondition> {
  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'accountId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'accountId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'accountId', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  accountIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'accountId', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  createdAtEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'createdAt', value: value),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  createdAtGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  createdAtLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'createdAt',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  createdAtBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'createdAt',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition> idEqualTo(
    Id value,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'manifestCiphertext', value: value),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'manifestCiphertext',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'manifestCiphertext',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'manifestCiphertext',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'manifestCiphertext',
        length,
        true,
        length,
        true,
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'manifestCiphertext', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'manifestCiphertext', 0, false, 999999, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'manifestCiphertext', 0, true, length, include);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'manifestCiphertext',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestCiphertextLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'manifestCiphertext',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestLengthEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'manifestLength', value: value),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestLengthGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'manifestLength',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestLengthLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'manifestLength',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  manifestLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'manifestLength',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'objectHashes',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'objectHashes',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'objectHashes',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'objectHashes',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'objectHashes',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'objectHashes',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'objectHashes',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'objectHashes',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'objectHashes', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesElementIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'objectHashes', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectHashes', length, true, length, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectHashes', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectHashes', 0, false, 999999, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectHashes', 0, true, length, include);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectHashes', length, include, 999999, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectHashesLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'objectHashes',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'objectLengths', value: value),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'objectLengths',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'objectLengths',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'objectLengths',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectLengths', length, true, length, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectLengths', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectLengths', 0, false, 999999, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectLengths', 0, true, length, include);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'objectLengths', length, include, 999999, true);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  objectLengthsLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'objectLengths',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  remoteRevisionEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'remoteRevision', value: value),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  remoteRevisionGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'remoteRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  remoteRevisionLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'remoteRevision',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  remoteRevisionBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'remoteRevision',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'role',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'role',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'role',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'role',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'role',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'role',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'role',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'role',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'role', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  roleIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'role', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'rootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'rootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'rootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'rootId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'rootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'rootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'rootId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'rootId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'rootId', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  rootIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'rootId', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'serviceOrigin',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'serviceOrigin',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'serviceOrigin', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  serviceOriginIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'serviceOrigin', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'snapshotId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'snapshotId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'snapshotId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'snapshotId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'snapshotId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'snapshotId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'snapshotId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'snapshotId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'snapshotId', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  snapshotIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'snapshotId', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  sourceGenerationEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'sourceGeneration', value: value),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  sourceGenerationGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'sourceGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  sourceGenerationLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'sourceGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  sourceGenerationBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'sourceGeneration',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'vaultId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'vaultId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'vaultId', value: ''),
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterFilterCondition>
  vaultIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'vaultId', value: ''),
      );
    });
  }
}

extension SyncRootRecordQueryObject
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QFilterCondition> {}

extension SyncRootRecordQueryLinks
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QFilterCondition> {}

extension SyncRootRecordQuerySortBy
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QSortBy> {
  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> sortByAccountId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByAccountIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> sortByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByManifestLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'manifestLength', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByManifestLengthDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'manifestLength', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByRemoteRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'remoteRevision', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByRemoteRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'remoteRevision', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> sortByRole() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'role', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> sortByRoleDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'role', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> sortByRootId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'rootId', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByRootIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'rootId', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByServiceOrigin() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByServiceOriginDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortBySnapshotId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'snapshotId', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortBySnapshotIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'snapshotId', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortBySourceGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortBySourceGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> sortByVaultId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  sortByVaultIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.desc);
    });
  }
}

extension SyncRootRecordQuerySortThenBy
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QSortThenBy> {
  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> thenByAccountId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByAccountIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> thenByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByCreatedAtDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'createdAt', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByManifestLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'manifestLength', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByManifestLengthDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'manifestLength', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByRemoteRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'remoteRevision', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByRemoteRevisionDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'remoteRevision', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> thenByRole() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'role', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> thenByRoleDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'role', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> thenByRootId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'rootId', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByRootIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'rootId', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByServiceOrigin() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByServiceOriginDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenBySnapshotId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'snapshotId', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenBySnapshotIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'snapshotId', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenBySourceGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenBySourceGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sourceGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy> thenByVaultId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.asc);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QAfterSortBy>
  thenByVaultIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.desc);
    });
  }
}

extension SyncRootRecordQueryWhereDistinct
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct> {
  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct> distinctByAccountId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'accountId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct>
  distinctByCreatedAt() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'createdAt');
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct>
  distinctByManifestCiphertext() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'manifestCiphertext');
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct>
  distinctByManifestLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'manifestLength');
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct>
  distinctByObjectHashes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'objectHashes');
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct>
  distinctByObjectLengths() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'objectLengths');
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct>
  distinctByRemoteRevision() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'remoteRevision');
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct> distinctByRole({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'role', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct> distinctByRootId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'rootId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct>
  distinctByServiceOrigin({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'serviceOrigin',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct> distinctBySnapshotId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'snapshotId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct>
  distinctBySourceGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'sourceGeneration');
    });
  }

  QueryBuilder<SyncRootRecord, SyncRootRecord, QDistinct> distinctByVaultId({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'vaultId', caseSensitive: caseSensitive);
    });
  }
}

extension SyncRootRecordQueryProperty
    on QueryBuilder<SyncRootRecord, SyncRootRecord, QQueryProperty> {
  QueryBuilder<SyncRootRecord, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<SyncRootRecord, String, QQueryOperations> accountIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'accountId');
    });
  }

  QueryBuilder<SyncRootRecord, int, QQueryOperations> createdAtProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'createdAt');
    });
  }

  QueryBuilder<SyncRootRecord, List<int>, QQueryOperations>
  manifestCiphertextProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'manifestCiphertext');
    });
  }

  QueryBuilder<SyncRootRecord, int, QQueryOperations> manifestLengthProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'manifestLength');
    });
  }

  QueryBuilder<SyncRootRecord, List<String>, QQueryOperations>
  objectHashesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'objectHashes');
    });
  }

  QueryBuilder<SyncRootRecord, List<int>, QQueryOperations>
  objectLengthsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'objectLengths');
    });
  }

  QueryBuilder<SyncRootRecord, int, QQueryOperations> remoteRevisionProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'remoteRevision');
    });
  }

  QueryBuilder<SyncRootRecord, String, QQueryOperations> roleProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'role');
    });
  }

  QueryBuilder<SyncRootRecord, String, QQueryOperations> rootIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'rootId');
    });
  }

  QueryBuilder<SyncRootRecord, String, QQueryOperations>
  serviceOriginProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'serviceOrigin');
    });
  }

  QueryBuilder<SyncRootRecord, String, QQueryOperations> snapshotIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'snapshotId');
    });
  }

  QueryBuilder<SyncRootRecord, int, QQueryOperations>
  sourceGenerationProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'sourceGeneration');
    });
  }

  QueryBuilder<SyncRootRecord, String, QQueryOperations> vaultIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'vaultId');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetSyncObjectRecordCollection on Isar {
  IsarCollection<SyncObjectRecord> get syncObjectRecords => this.collection();
}

const SyncObjectRecordSchema = CollectionSchema(
  name: r'SyncObjectRecord',
  id: 444245940039969095,
  properties: {
    r'accountId': PropertySchema(
      id: 0,
      name: r'accountId',
      type: IsarType.string,
    ),
    r'cipherBytes': PropertySchema(
      id: 1,
      name: r'cipherBytes',
      type: IsarType.byteList,
    ),
    r'cipherLength': PropertySchema(
      id: 2,
      name: r'cipherLength',
      type: IsarType.long,
    ),
    r'locallyPreparedCredential': PropertySchema(
      id: 3,
      name: r'locallyPreparedCredential',
      type: IsarType.byteList,
    ),
    r'objectKey': PropertySchema(
      id: 4,
      name: r'objectKey',
      type: IsarType.string,
    ),
    r'preparedAgainstGeneration': PropertySchema(
      id: 5,
      name: r'preparedAgainstGeneration',
      type: IsarType.long,
    ),
    r'preparedCredentialId': PropertySchema(
      id: 6,
      name: r'preparedCredentialId',
      type: IsarType.string,
    ),
    r'preparedLength': PropertySchema(
      id: 7,
      name: r'preparedLength',
      type: IsarType.long,
    ),
    r'reservedLength': PropertySchema(
      id: 8,
      name: r'reservedLength',
      type: IsarType.long,
    ),
    r'serviceOrigin': PropertySchema(
      id: 9,
      name: r'serviceOrigin',
      type: IsarType.string,
    ),
    r'sha256': PropertySchema(id: 10, name: r'sha256', type: IsarType.string),
    r'vaultId': PropertySchema(id: 11, name: r'vaultId', type: IsarType.string),
  },

  estimateSize: _syncObjectRecordEstimateSize,
  serialize: _syncObjectRecordSerialize,
  deserialize: _syncObjectRecordDeserialize,
  deserializeProp: _syncObjectRecordDeserializeProp,
  idName: r'id',
  indexes: {
    r'objectKey': IndexSchema(
      id: 999018256963986041,
      name: r'objectKey',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'objectKey',
          type: IndexType.hash,
          caseSensitive: true,
        ),
      ],
    ),
  },
  links: {},
  embeddedSchemas: {},

  getId: _syncObjectRecordGetId,
  getLinks: _syncObjectRecordGetLinks,
  attach: _syncObjectRecordAttach,
  version: '3.4.1',
);

int _syncObjectRecordEstimateSize(
  SyncObjectRecord object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.accountId.length * 3;
  bytesCount += 3 + object.cipherBytes.length;
  {
    final value = object.locallyPreparedCredential;
    if (value != null) {
      bytesCount += 3 + value.length;
    }
  }
  bytesCount += 3 + object.objectKey.length * 3;
  {
    final value = object.preparedCredentialId;
    if (value != null) {
      bytesCount += 3 + value.length * 3;
    }
  }
  bytesCount += 3 + object.serviceOrigin.length * 3;
  bytesCount += 3 + object.sha256.length * 3;
  bytesCount += 3 + object.vaultId.length * 3;
  return bytesCount;
}

void _syncObjectRecordSerialize(
  SyncObjectRecord object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeString(offsets[0], object.accountId);
  writer.writeByteList(offsets[1], object.cipherBytes);
  writer.writeLong(offsets[2], object.cipherLength);
  writer.writeByteList(offsets[3], object.locallyPreparedCredential);
  writer.writeString(offsets[4], object.objectKey);
  writer.writeLong(offsets[5], object.preparedAgainstGeneration);
  writer.writeString(offsets[6], object.preparedCredentialId);
  writer.writeLong(offsets[7], object.preparedLength);
  writer.writeLong(offsets[8], object.reservedLength);
  writer.writeString(offsets[9], object.serviceOrigin);
  writer.writeString(offsets[10], object.sha256);
  writer.writeString(offsets[11], object.vaultId);
}

SyncObjectRecord _syncObjectRecordDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = SyncObjectRecord();
  object.accountId = reader.readString(offsets[0]);
  object.cipherBytes = reader.readByteList(offsets[1]) ?? [];
  object.cipherLength = reader.readLong(offsets[2]);
  object.id = id;
  object.locallyPreparedCredential = reader.readByteList(offsets[3]);
  object.objectKey = reader.readString(offsets[4]);
  object.preparedAgainstGeneration = reader.readLongOrNull(offsets[5]);
  object.preparedCredentialId = reader.readStringOrNull(offsets[6]);
  object.preparedLength = reader.readLong(offsets[7]);
  object.reservedLength = reader.readLong(offsets[8]);
  object.serviceOrigin = reader.readString(offsets[9]);
  object.sha256 = reader.readString(offsets[10]);
  object.vaultId = reader.readString(offsets[11]);
  return object;
}

P _syncObjectRecordDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readString(offset)) as P;
    case 1:
      return (reader.readByteList(offset) ?? []) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readByteList(offset)) as P;
    case 4:
      return (reader.readString(offset)) as P;
    case 5:
      return (reader.readLongOrNull(offset)) as P;
    case 6:
      return (reader.readStringOrNull(offset)) as P;
    case 7:
      return (reader.readLong(offset)) as P;
    case 8:
      return (reader.readLong(offset)) as P;
    case 9:
      return (reader.readString(offset)) as P;
    case 10:
      return (reader.readString(offset)) as P;
    case 11:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _syncObjectRecordGetId(SyncObjectRecord object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _syncObjectRecordGetLinks(SyncObjectRecord object) {
  return [];
}

void _syncObjectRecordAttach(
  IsarCollection<dynamic> col,
  Id id,
  SyncObjectRecord object,
) {
  object.id = id;
}

extension SyncObjectRecordByIndex on IsarCollection<SyncObjectRecord> {
  Future<SyncObjectRecord?> getByObjectKey(String objectKey) {
    return getByIndex(r'objectKey', [objectKey]);
  }

  SyncObjectRecord? getByObjectKeySync(String objectKey) {
    return getByIndexSync(r'objectKey', [objectKey]);
  }

  Future<bool> deleteByObjectKey(String objectKey) {
    return deleteByIndex(r'objectKey', [objectKey]);
  }

  bool deleteByObjectKeySync(String objectKey) {
    return deleteByIndexSync(r'objectKey', [objectKey]);
  }

  Future<List<SyncObjectRecord?>> getAllByObjectKey(
    List<String> objectKeyValues,
  ) {
    final values = objectKeyValues.map((e) => [e]).toList();
    return getAllByIndex(r'objectKey', values);
  }

  List<SyncObjectRecord?> getAllByObjectKeySync(List<String> objectKeyValues) {
    final values = objectKeyValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'objectKey', values);
  }

  Future<int> deleteAllByObjectKey(List<String> objectKeyValues) {
    final values = objectKeyValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'objectKey', values);
  }

  int deleteAllByObjectKeySync(List<String> objectKeyValues) {
    final values = objectKeyValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'objectKey', values);
  }

  Future<Id> putByObjectKey(SyncObjectRecord object) {
    return putByIndex(r'objectKey', object);
  }

  Id putByObjectKeySync(SyncObjectRecord object, {bool saveLinks = true}) {
    return putByIndexSync(r'objectKey', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllByObjectKey(List<SyncObjectRecord> objects) {
    return putAllByIndex(r'objectKey', objects);
  }

  List<Id> putAllByObjectKeySync(
    List<SyncObjectRecord> objects, {
    bool saveLinks = true,
  }) {
    return putAllByIndexSync(r'objectKey', objects, saveLinks: saveLinks);
  }
}

extension SyncObjectRecordQueryWhereSort
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QWhere> {
  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension SyncObjectRecordQueryWhere
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QWhereClause> {
  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterWhereClause> idEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterWhereClause>
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterWhereClause>
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterWhereClause>
  objectKeyEqualTo(String objectKey) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IndexWhereClause.equalTo(indexName: r'objectKey', value: [objectKey]),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterWhereClause>
  objectKeyNotEqualTo(String objectKey) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'objectKey',
                lower: [],
                upper: [objectKey],
                includeUpper: false,
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'objectKey',
                lower: [objectKey],
                includeLower: false,
                upper: [],
              ),
            );
      } else {
        return query
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'objectKey',
                lower: [objectKey],
                includeLower: false,
                upper: [],
              ),
            )
            .addWhereClause(
              IndexWhereClause.between(
                indexName: r'objectKey',
                lower: [],
                upper: [objectKey],
                includeUpper: false,
              ),
            );
      }
    });
  }
}

extension SyncObjectRecordQueryFilter
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QFilterCondition> {
  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'accountId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'accountId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'accountId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'accountId', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  accountIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'accountId', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'cipherBytes', value: value),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'cipherBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'cipherBytes',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'cipherBytes',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'cipherBytes', length, true, length, true);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'cipherBytes', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'cipherBytes', 0, false, 999999, true);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'cipherBytes', 0, true, length, include);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'cipherBytes', length, include, 999999, true);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherBytesLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'cipherBytes',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherLengthEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'cipherLength', value: value),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherLengthGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'cipherLength',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherLengthLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'cipherLength',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  cipherLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'cipherLength',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'locallyPreparedCredential'),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'locallyPreparedCredential'),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'locallyPreparedCredential',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialElementGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'locallyPreparedCredential',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'locallyPreparedCredential',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'locallyPreparedCredential',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'locallyPreparedCredential',
        length,
        true,
        length,
        true,
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'locallyPreparedCredential', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'locallyPreparedCredential',
        0,
        false,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'locallyPreparedCredential',
        0,
        true,
        length,
        include,
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialLengthGreaterThan(
    int length, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'locallyPreparedCredential',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  locallyPreparedCredentialLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'locallyPreparedCredential',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'objectKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'objectKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'objectKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'objectKey',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'objectKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'objectKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'objectKey',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'objectKey',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'objectKey', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  objectKeyIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'objectKey', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedAgainstGenerationIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'preparedAgainstGeneration'),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedAgainstGenerationIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'preparedAgainstGeneration'),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedAgainstGenerationEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'preparedAgainstGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedAgainstGenerationGreaterThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'preparedAgainstGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedAgainstGenerationLessThan(int? value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'preparedAgainstGeneration',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedAgainstGenerationBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'preparedAgainstGeneration',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'preparedCredentialId'),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'preparedCredentialId'),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdEqualTo(String? value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'preparedCredentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdGreaterThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'preparedCredentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdLessThan(
    String? value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'preparedCredentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdBetween(
    String? lower,
    String? upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'preparedCredentialId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'preparedCredentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'preparedCredentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'preparedCredentialId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'preparedCredentialId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'preparedCredentialId', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedCredentialIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          property: r'preparedCredentialId',
          value: '',
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedLengthEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'preparedLength', value: value),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedLengthGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'preparedLength',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedLengthLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'preparedLength',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  preparedLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'preparedLength',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  reservedLengthEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'reservedLength', value: value),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  reservedLengthGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'reservedLength',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  reservedLengthLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'reservedLength',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  reservedLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'reservedLength',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'serviceOrigin',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'serviceOrigin',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'serviceOrigin',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'serviceOrigin', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  serviceOriginIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'serviceOrigin', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256EqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'sha256',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256GreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'sha256',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256LessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'sha256',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256Between(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'sha256',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256StartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'sha256',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256EndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'sha256',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256Contains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'sha256',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256Matches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'sha256',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256IsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'sha256', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  sha256IsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'sha256', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdEqualTo(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'vaultId',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdStartsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.startsWith(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdEndsWith(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.endsWith(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.contains(
          property: r'vaultId',
          value: value,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.matches(
          property: r'vaultId',
          wildcard: pattern,
          caseSensitive: caseSensitive,
        ),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'vaultId', value: ''),
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterFilterCondition>
  vaultIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(property: r'vaultId', value: ''),
      );
    });
  }
}

extension SyncObjectRecordQueryObject
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QFilterCondition> {}

extension SyncObjectRecordQueryLinks
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QFilterCondition> {}

extension SyncObjectRecordQuerySortBy
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QSortBy> {
  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByAccountId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByAccountIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByCipherLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'cipherLength', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByCipherLengthDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'cipherLength', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByObjectKey() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'objectKey', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByObjectKeyDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'objectKey', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByPreparedAgainstGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedAgainstGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByPreparedAgainstGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedAgainstGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByPreparedCredentialId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedCredentialId', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByPreparedCredentialIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedCredentialId', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByPreparedLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedLength', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByPreparedLengthDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedLength', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByReservedLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'reservedLength', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByReservedLengthDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'reservedLength', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByServiceOrigin() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByServiceOriginDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortBySha256() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sha256', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortBySha256Desc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sha256', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByVaultId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  sortByVaultIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.desc);
    });
  }
}

extension SyncObjectRecordQuerySortThenBy
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QSortThenBy> {
  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByAccountId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByAccountIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'accountId', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByCipherLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'cipherLength', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByCipherLengthDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'cipherLength', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByObjectKey() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'objectKey', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByObjectKeyDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'objectKey', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByPreparedAgainstGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedAgainstGeneration', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByPreparedAgainstGenerationDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedAgainstGeneration', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByPreparedCredentialId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedCredentialId', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByPreparedCredentialIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedCredentialId', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByPreparedLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedLength', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByPreparedLengthDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'preparedLength', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByReservedLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'reservedLength', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByReservedLengthDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'reservedLength', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByServiceOrigin() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByServiceOriginDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'serviceOrigin', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenBySha256() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sha256', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenBySha256Desc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'sha256', Sort.desc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByVaultId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.asc);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QAfterSortBy>
  thenByVaultIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'vaultId', Sort.desc);
    });
  }
}

extension SyncObjectRecordQueryWhereDistinct
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct> {
  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByAccountId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'accountId', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByCipherBytes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'cipherBytes');
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByCipherLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'cipherLength');
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByLocallyPreparedCredential() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'locallyPreparedCredential');
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByObjectKey({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'objectKey', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByPreparedAgainstGeneration() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'preparedAgainstGeneration');
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByPreparedCredentialId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'preparedCredentialId',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByPreparedLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'preparedLength');
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByReservedLength() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'reservedLength');
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByServiceOrigin({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(
        r'serviceOrigin',
        caseSensitive: caseSensitive,
      );
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct> distinctBySha256({
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'sha256', caseSensitive: caseSensitive);
    });
  }

  QueryBuilder<SyncObjectRecord, SyncObjectRecord, QDistinct>
  distinctByVaultId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'vaultId', caseSensitive: caseSensitive);
    });
  }
}

extension SyncObjectRecordQueryProperty
    on QueryBuilder<SyncObjectRecord, SyncObjectRecord, QQueryProperty> {
  QueryBuilder<SyncObjectRecord, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<SyncObjectRecord, String, QQueryOperations> accountIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'accountId');
    });
  }

  QueryBuilder<SyncObjectRecord, List<int>, QQueryOperations>
  cipherBytesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'cipherBytes');
    });
  }

  QueryBuilder<SyncObjectRecord, int, QQueryOperations> cipherLengthProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'cipherLength');
    });
  }

  QueryBuilder<SyncObjectRecord, List<int>?, QQueryOperations>
  locallyPreparedCredentialProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'locallyPreparedCredential');
    });
  }

  QueryBuilder<SyncObjectRecord, String, QQueryOperations> objectKeyProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'objectKey');
    });
  }

  QueryBuilder<SyncObjectRecord, int?, QQueryOperations>
  preparedAgainstGenerationProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'preparedAgainstGeneration');
    });
  }

  QueryBuilder<SyncObjectRecord, String?, QQueryOperations>
  preparedCredentialIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'preparedCredentialId');
    });
  }

  QueryBuilder<SyncObjectRecord, int, QQueryOperations>
  preparedLengthProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'preparedLength');
    });
  }

  QueryBuilder<SyncObjectRecord, int, QQueryOperations>
  reservedLengthProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'reservedLength');
    });
  }

  QueryBuilder<SyncObjectRecord, String, QQueryOperations>
  serviceOriginProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'serviceOrigin');
    });
  }

  QueryBuilder<SyncObjectRecord, String, QQueryOperations> sha256Property() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'sha256');
    });
  }

  QueryBuilder<SyncObjectRecord, String, QQueryOperations> vaultIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'vaultId');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types, experimental_member_use

extension GetSyncSecretRecordCollection on Isar {
  IsarCollection<SyncSecretRecord> get syncSecretRecords => this.collection();
}

const SyncSecretRecordSchema = CollectionSchema(
  name: r'SyncSecretRecord',
  id: 3293522819858088235,
  properties: {
    r'protectedAccess': PropertySchema(
      id: 0,
      name: r'protectedAccess',
      type: IsarType.byteList,
    ),
    r'protectedRefresh': PropertySchema(
      id: 1,
      name: r'protectedRefresh',
      type: IsarType.byteList,
    ),
    r'protectedStatusProof': PropertySchema(
      id: 2,
      name: r'protectedStatusProof',
      type: IsarType.byteList,
    ),
    r'protectedVaultRootKey': PropertySchema(
      id: 3,
      name: r'protectedVaultRootKey',
      type: IsarType.byteList,
    ),
  },

  estimateSize: _syncSecretRecordEstimateSize,
  serialize: _syncSecretRecordSerialize,
  deserialize: _syncSecretRecordDeserialize,
  deserializeProp: _syncSecretRecordDeserializeProp,
  idName: r'id',
  indexes: {},
  links: {},
  embeddedSchemas: {},

  getId: _syncSecretRecordGetId,
  getLinks: _syncSecretRecordGetLinks,
  attach: _syncSecretRecordAttach,
  version: '3.4.1',
);

int _syncSecretRecordEstimateSize(
  SyncSecretRecord object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  {
    final value = object.protectedAccess;
    if (value != null) {
      bytesCount += 3 + value.length;
    }
  }
  {
    final value = object.protectedRefresh;
    if (value != null) {
      bytesCount += 3 + value.length;
    }
  }
  {
    final value = object.protectedStatusProof;
    if (value != null) {
      bytesCount += 3 + value.length;
    }
  }
  {
    final value = object.protectedVaultRootKey;
    if (value != null) {
      bytesCount += 3 + value.length;
    }
  }
  return bytesCount;
}

void _syncSecretRecordSerialize(
  SyncSecretRecord object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeByteList(offsets[0], object.protectedAccess);
  writer.writeByteList(offsets[1], object.protectedRefresh);
  writer.writeByteList(offsets[2], object.protectedStatusProof);
  writer.writeByteList(offsets[3], object.protectedVaultRootKey);
}

SyncSecretRecord _syncSecretRecordDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = SyncSecretRecord();
  object.id = id;
  object.protectedAccess = reader.readByteList(offsets[0]);
  object.protectedRefresh = reader.readByteList(offsets[1]);
  object.protectedStatusProof = reader.readByteList(offsets[2]);
  object.protectedVaultRootKey = reader.readByteList(offsets[3]);
  return object;
}

P _syncSecretRecordDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readByteList(offset)) as P;
    case 1:
      return (reader.readByteList(offset)) as P;
    case 2:
      return (reader.readByteList(offset)) as P;
    case 3:
      return (reader.readByteList(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _syncSecretRecordGetId(SyncSecretRecord object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _syncSecretRecordGetLinks(SyncSecretRecord object) {
  return [];
}

void _syncSecretRecordAttach(
  IsarCollection<dynamic> col,
  Id id,
  SyncSecretRecord object,
) {
  object.id = id;
}

extension SyncSecretRecordQueryWhereSort
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QWhere> {
  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension SyncSecretRecordQueryWhere
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QWhereClause> {
  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterWhereClause> idEqualTo(
    Id id,
  ) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(lower: id, upper: id));
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterWhereClause>
  idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterWhereClause>
  idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterWhereClause>
  idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterWhereClause> idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.between(
          lower: lowerId,
          includeLower: includeLower,
          upper: upperId,
          includeUpper: includeUpper,
        ),
      );
    });
  }
}

extension SyncSecretRecordQueryFilter
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QFilterCondition> {
  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'id', value: value),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  idGreaterThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  idLessThan(Id value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'id',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'id',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'protectedAccess'),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'protectedAccess'),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'protectedAccess', value: value),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'protectedAccess',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'protectedAccess',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'protectedAccess',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedAccess', length, true, length, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedAccess', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedAccess', 0, false, 999999, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedAccess', 0, true, length, include);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedAccess',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedAccessLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedAccess',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'protectedRefresh'),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'protectedRefresh'),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(property: r'protectedRefresh', value: value),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'protectedRefresh',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'protectedRefresh',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'protectedRefresh',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedRefresh', length, true, length, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedRefresh', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedRefresh', 0, false, 999999, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedRefresh', 0, true, length, include);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedRefresh',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedRefreshLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedRefresh',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'protectedStatusProof'),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'protectedStatusProof'),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'protectedStatusProof',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'protectedStatusProof',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'protectedStatusProof',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'protectedStatusProof',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedStatusProof',
        length,
        true,
        length,
        true,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedStatusProof', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedStatusProof', 0, false, 999999, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedStatusProof',
        0,
        true,
        length,
        include,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedStatusProof',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedStatusProofLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedStatusProof',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNull(property: r'protectedVaultRootKey'),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        const FilterCondition.isNotNull(property: r'protectedVaultRootKey'),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.equalTo(
          property: r'protectedVaultRootKey',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyElementGreaterThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.greaterThan(
          include: include,
          property: r'protectedVaultRootKey',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyElementLessThan(int value, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.lessThan(
          include: include,
          property: r'protectedVaultRootKey',
          value: value,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(
        FilterCondition.between(
          property: r'protectedVaultRootKey',
          lower: lower,
          includeLower: includeLower,
          upper: upper,
          includeUpper: includeUpper,
        ),
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedVaultRootKey',
        length,
        true,
        length,
        true,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedVaultRootKey', 0, true, 0, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(r'protectedVaultRootKey', 0, false, 999999, true);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyLengthLessThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedVaultRootKey',
        0,
        true,
        length,
        include,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyLengthGreaterThan(int length, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedVaultRootKey',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterFilterCondition>
  protectedVaultRootKeyLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'protectedVaultRootKey',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
    });
  }
}

extension SyncSecretRecordQueryObject
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QFilterCondition> {}

extension SyncSecretRecordQueryLinks
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QFilterCondition> {}

extension SyncSecretRecordQuerySortBy
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QSortBy> {}

extension SyncSecretRecordQuerySortThenBy
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QSortThenBy> {
  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterSortBy> thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QAfterSortBy>
  thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }
}

extension SyncSecretRecordQueryWhereDistinct
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QDistinct> {
  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QDistinct>
  distinctByProtectedAccess() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'protectedAccess');
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QDistinct>
  distinctByProtectedRefresh() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'protectedRefresh');
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QDistinct>
  distinctByProtectedStatusProof() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'protectedStatusProof');
    });
  }

  QueryBuilder<SyncSecretRecord, SyncSecretRecord, QDistinct>
  distinctByProtectedVaultRootKey() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'protectedVaultRootKey');
    });
  }
}

extension SyncSecretRecordQueryProperty
    on QueryBuilder<SyncSecretRecord, SyncSecretRecord, QQueryProperty> {
  QueryBuilder<SyncSecretRecord, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<SyncSecretRecord, List<int>?, QQueryOperations>
  protectedAccessProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'protectedAccess');
    });
  }

  QueryBuilder<SyncSecretRecord, List<int>?, QQueryOperations>
  protectedRefreshProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'protectedRefresh');
    });
  }

  QueryBuilder<SyncSecretRecord, List<int>?, QQueryOperations>
  protectedStatusProofProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'protectedStatusProof');
    });
  }

  QueryBuilder<SyncSecretRecord, List<int>?, QQueryOperations>
  protectedVaultRootKeyProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'protectedVaultRootKey');
    });
  }
}
