param(
    [string]$Installer = 'output/release/ServerDeckSetup.exe',
    [string]$Audit = 'output/release-evidence/setup-audit.json',
    [string]$Policy = 'release/update-policy.json',
    [string]$PqPolicy = 'release/update-policy-pq.json',
    [string]$PqSeed = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ServerDeckPublisher/keys/serverdeck-updates-pq-v1.seed'),
    [string]$PqKeyId = 'serverdeck-updates-pq-v1',
    [string]$Publisher = 'build/pq-publisher/Release/serverdeck_pq_publisher.exe',
    [switch]$BootstrapFromLegacyCatalog,
    [string]$Notes,
    [string]$PrivateKey = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ServerDeckPublisher/keys/serverdeck-updates-v1.pem'),
    [string]$KeyId = 'serverdeck-updates-v1',
    [string]$PreviousCatalog,
    [switch]$FirstRelease,
    [switch]$LegacyChannel
)

# Prepare public release assets locally. No upload or private-key output.
$ErrorActionPreference = 'Stop'
$signer = $null; $verifier = $null; $previousPayload = $null; $stage = $null
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    if ((!$PreviousCatalog -and !$FirstRelease) -or ($PreviousCatalog -and $FirstRelease)) { throw 'Choose previous catalog or explicit first release' }
    $public = Get-Content -LiteralPath $Policy -Raw | ConvertFrom-Json
    $signer = [Security.Cryptography.ECDsa]::Create()
    $signer.ImportFromPem([IO.File]::ReadAllText((Resolve-Path -LiteralPath $PrivateKey).Path))
    $parameters = $signer.ExportParameters($false)
    if ($parameters.Curve.Oid.Value -ne '1.2.840.10045.3.1.7') { throw 'P256 required' }
    $point = [Convert]::ToHexString($parameters.Q.X + $parameters.Q.Y).ToLowerInvariant()
    if (@($public.keys | Where-Object { $_.id -ceq $KeyId -and $_.p256 -ceq $point }).Count -ne 1) { throw 'Signing key differs from embedded trust' }
    $version = (Get-Content -LiteralPath $Audit -Raw | ConvertFrom-Json).version
    if (!$Notes) { $Notes = "release/notes/$version.md" }
    $directory = Split-Path -Parent ([IO.Path]::GetFullPath($Installer))
    $stage = Join-Path $directory ('catalog-stage.' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $stage | Out-Null
    $payload = Join-Path $stage 'update-payload.txt'
    $catalog = Join-Path $stage 'serverdeck-update-catalog.txt'
    $pqCatalog = Join-Path $stage 'serverdeck-update-catalog-pq.txt'
    $completePair = Test-Path -LiteralPath (Join-Path $directory 'catalog-pair.json')
    if (!$completePair -and ((Test-Path -LiteralPath (Join-Path $directory 'serverdeck-update-catalog.txt')) -or (Test-Path -LiteralPath (Join-Path $directory 'serverdeck-update-catalog-pq.txt')))) { throw 'Incomplete pair exists; refusing overwrite' }
    $arguments = @('tools/prepare-release-payload.py', '--installer', $Installer, '--audit', $Audit,
        '--policy', $Policy, '--notes', $Notes, '--output', $payload)
    if ($LegacyChannel) { $arguments += '--legacy-channel' }
    if ($completePair) {
        & python tools/pq-catalog.py check-pair --directory $directory
        if ($LASTEXITCODE) { throw 'Existing pair differs from marker' }
        & python tools/pq-catalog.py verify --catalog (Join-Path $directory 'serverdeck-update-catalog-pq.txt') --policy $PqPolicy --publisher $Publisher
        if ($LASTEXITCODE) { throw 'Existing PQ pair signature invalid' }
        $existing = [IO.File]::ReadAllText((Join-Path $directory 'serverdeck-update-catalog-pq.txt')).Split("`n", 6)
        $arguments += @('--issued', $existing[4])
    }
    if ($PreviousCatalog) {
        $previousPayload = Join-Path $stage 'previous-payload.tmp'
        if (!$BootstrapFromLegacyCatalog) {
            & python tools/pq-catalog.py verify --catalog $PreviousCatalog --policy $PqPolicy --publisher $Publisher --payload $previousPayload
            if ($LASTEXITCODE) { throw 'Previous PQ catalog required; no automatic legacy fallback' }
        } else {
        $bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $PreviousCatalog).Path)
        if ($bytes.Length -gt 131072 -or ($bytes | Where-Object { $_ -eq 0 -or $_ -eq 13 -or $_ -gt 127 }).Count) { throw 'Invalid previous catalog bounds' }
        $parts = [Text.Encoding]::ASCII.GetString($bytes).Split("`n", 4)
        if ($parts.Count -ne 4 -or $parts[0] -cne 'SDCATALOG002' -or $parts[2] -cnotmatch '\A[0-9a-f]{128}\z') { throw 'Invalid previous envelope' }
        $root = @($public.keys | Where-Object { $_.id -ceq $parts[1] })
        if ($root.Count -ne 1) { throw 'Unknown previous signing key' }
        $raw = [Convert]::FromHexString($root[0].p256)
        if ($raw.Length -ne 64) { throw 'Invalid public point' }
        $ec = [Security.Cryptography.ECParameters]::new()
        $ec.Curve = [Security.Cryptography.ECCurve+NamedCurves]::nistP256
        $q = [Security.Cryptography.ECPoint]::new(); $q.X = $raw[0..31]; $q.Y = $raw[32..63]; $ec.Q = $q
        $verifier = [Security.Cryptography.ECDsa]::Create($ec)
        $prior = [Text.Encoding]::ASCII.GetBytes($parts[3])
        if (!$verifier.VerifyData($prior, [Convert]::FromHexString($parts[2]), [Security.Cryptography.HashAlgorithmName]::SHA256,
            [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)) { throw 'Invalid previous signature' }
        [IO.File]::WriteAllBytes($previousPayload, $prior)
        }
        $arguments += @('--previous-payload', $previousPayload)
    } elseif ($BootstrapFromLegacyCatalog) { throw 'Bootstrap requires an authenticated previous legacy catalog' }
    # Bind the new trust resource independently of the preserved legacy payload audit.
    & python -c 'import importlib.util,pathlib,sys; s=importlib.util.spec_from_file_location("p", "tools/package-installer.py"); p=importlib.util.module_from_spec(s); s.loader.exec_module(p); raw=pathlib.Path(sys.argv[2]).read_bytes(); import json; canonical=p.canonical_policy(raw,json.loads(raw)["storeFormat"],True,pq=True); assert p.resource_bytes(sys.argv[1],"SERVERDECK_PQ_TRUST_V1")==canonical' $Installer $PqPolicy
    if ($LASTEXITCODE) { throw 'Installer PQ trust mismatch' }
    & python @arguments
    if ($LASTEXITCODE -ne 0) { throw 'Payload preparation failed' }
    if ($completePair) {
        $existingPayload = [IO.File]::ReadAllText((Join-Path $directory 'serverdeck-update-catalog-pq.txt')).Split("`n", 4)[3]
        if ($existingPayload -cne [IO.File]::ReadAllText($payload)) { throw 'Existing pair payload differs; refusing overwrite' }
        $legacy = [IO.File]::ReadAllText((Join-Path $directory 'serverdeck-update-catalog.txt')).Split("`n", 4)
        if ($legacy[0] -cne 'SDCATALOG002' -or $legacy[1] -cne $KeyId -or $legacy[2] -cnotmatch '\A[0-9a-f]{128}\z' -or !$signer.VerifyData([Text.Encoding]::ASCII.GetBytes($existingPayload), [Convert]::FromHexString($legacy[2]), [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)) { throw 'Existing legacy signature invalid' }
        Write-Output 'Exact verified release pair already prepared. Nothing uploaded.'
        return
    }
    & ./tools/sign-update-catalog.ps1 -Payload $payload -PrivateKey $PrivateKey -KeyId $KeyId -Catalog $catalog
    if ($LASTEXITCODE -ne 0) { throw 'Catalog signing failed' }
    & python tools/pq-catalog.py sign --payload $payload --seed $PqSeed --policy $PqPolicy --key-id $PqKeyId --publisher $Publisher --catalog $pqCatalog
    if ($LASTEXITCODE) { throw 'PQ catalog signing failed' }
    & python tools/pq-catalog.py commit-pair --directory $stage
    if ($LASTEXITCODE) { throw 'Staged pair invalid' }
    foreach ($name in @('serverdeck-update-catalog.txt', 'serverdeck-update-catalog-pq.txt')) {
        [IO.File]::Move((Join-Path $stage $name), (Join-Path $directory $name), $false)
    }
    # Commit marker becomes visible last. Readers must validate it before upload.
    [IO.File]::Move((Join-Path $stage 'catalog-pair.json'), (Join-Path $directory 'catalog-pair.json'), $false)
    Write-Output "Prepared update-enabled release ${version}: installer and both signed catalogs. Nothing uploaded."
} catch {
    [Console]::Error.WriteLine('Release preparation failed. Choose -PreviousCatalog or -FirstRelease; check audited publishable assets, public policy, original publisher key and release notes.')
    exit 1
} finally {
    if ($signer) { $signer.Dispose() }; if ($verifier) { $verifier.Dispose() }
    if ($previousPayload -and (Test-Path -LiteralPath $previousPayload)) { Remove-Item -LiteralPath $previousPayload }
    if ($stage -and (Test-Path -LiteralPath $stage)) {
        # Stage is a freshly created GUID child of the explicitly chosen output directory.
        $resolvedStage = [IO.Path]::GetFullPath($stage)
        if ([IO.Path]::GetDirectoryName($resolvedStage) -cne [IO.Path]::GetFullPath($directory)) { throw 'Unexpected staging path' }
        Remove-Item -LiteralPath $resolvedStage -Recurse
    }
    Pop-Location
}
