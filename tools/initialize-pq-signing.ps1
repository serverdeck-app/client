param(
    [string]$Policy = (Join-Path $PSScriptRoot '../release/update-policy-pq.json'),
    [string]$KeyId = 'serverdeck-updates-pq-v1',
    [string]$KeyDirectory = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ServerDeckPublisher/keys'),
    [string]$Publisher = (Join-Path $PSScriptRoot '../build/pq-publisher/Release/serverdeck_pq_publisher.exe'),
    [switch]$RecoverExistingSeed
)
# Explicit local provisioning only. No build calls this script.
$ErrorActionPreference = 'Stop'
$lock = $null; $temporary = $null; $seed = $null
try {
    if ($KeyId -cnotmatch '\A[a-z0-9-]{1,32}\z') { throw 'Invalid key id' }
    $KeyDirectory = [IO.Path]::GetFullPath($KeyDirectory)
    $Policy = [IO.Path]::GetFullPath($Policy)
    $Publisher = (Resolve-Path -LiteralPath $Publisher).Path
    $privateFile = Join-Path $KeyDirectory "$KeyId.seed"
    foreach ($candidate in @($privateFile, $Policy, (Join-Path $KeyDirectory 'pq-initialize.lock'))) {
        $checked = $candidate
        while ($checked) {
            if ((Test-Path -LiteralPath $checked) -and ((Get-Item -LiteralPath $checked -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Reparse path rejected' }
            $checked = [IO.Path]::GetDirectoryName($checked)
        }
    }
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $principals = @($sid, [Security.Principal.SecurityIdentifier]::new('S-1-5-18'))
    $directoryAcl = [Security.AccessControl.DirectorySecurity]::new()
    $directoryAcl.SetOwner($sid); $directoryAcl.SetAccessRuleProtection($true, $false)
    foreach ($principal in $principals) {
        $directoryAcl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($principal, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow'))
    }
    if (!(Test-Path -LiteralPath $KeyDirectory)) {
        [IO.FileSystemAclExtensions]::Create([IO.DirectoryInfo]::new($KeyDirectory), $directoryAcl)
    } else {
        $actual = Get-Acl -LiteralPath $KeyDirectory
        if ($actual.GetOwner([Security.Principal.SecurityIdentifier]).Value -ne $sid.Value) { throw 'Foreign key directory' }
        # Never silently retain additional principals with access to publisher keys.
        if (!$actual.AreAccessRulesProtected) { throw 'Publisher directory DACL is not protected' }
        foreach ($rule in $actual.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])) {
            if ($rule.AccessControlType -ne 'Allow' -or $rule.IdentityReference.Value -notin @($principals.Value)) { throw 'Unexpected publisher directory ACL' }
        }
    }
    $fileAcl = [Security.AccessControl.FileSecurity]::new()
    $fileAcl.SetOwner($sid); $fileAcl.SetAccessRuleProtection($true, $false)
    foreach ($principal in $principals) { $fileAcl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($principal, 'FullControl', 'Allow')) }
    $lockPath = Join-Path $KeyDirectory 'pq-initialize.lock'
    if (Test-Path -LiteralPath $lockPath) {
        $lock = [IO.File]::Open($lockPath, 'Open', 'ReadWrite', 'None')
    } else {
        $lock = [IO.FileSystemAclExtensions]::Create([IO.FileInfo]::new($lockPath), 'CreateNew', 'Write', 'None', 4096, 'WriteThrough', $fileAcl)
    }
    $hasPolicy = Test-Path -LiteralPath $Policy
    $hasSeed = Test-Path -LiteralPath $privateFile
    if ($hasPolicy -and !$hasSeed) { throw 'Restore original seed; refusing rotation' }
    if ($hasSeed -and !$hasPolicy -and !$RecoverExistingSeed) { throw 'Use explicit interrupted-provision recovery' }
    if (!$hasSeed) {
        if ($RecoverExistingSeed) { throw 'Recovery requires an existing seed' }
        $seed = [Security.Cryptography.RandomNumberGenerator]::GetBytes(32)
        $stream = [IO.FileSystemAclExtensions]::Create([IO.FileInfo]::new($privateFile), 'CreateNew', 'Write', 'None', 4096, 'WriteThrough', $fileAcl)
        try { $stream.Write($seed); $stream.Flush($true) } finally { $stream.Dispose(); [Array]::Clear($seed); $seed = $null }
    }
    $actual = Get-Acl -LiteralPath $privateFile
    if ($actual.GetOwner([Security.Principal.SecurityIdentifier]).Value -ne $sid.Value -or !$actual.AreAccessRulesProtected -or (Get-Item -LiteralPath $privateFile).Length -ne 32) { throw 'Invalid seed ownership or bounds' }
    foreach ($rule in $actual.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])) {
        if ($rule.AccessControlType -ne 'Allow' -or $rule.IdentityReference.Value -notin @($principals.Value)) { throw 'Unexpected seed ACL' }
    }
    $temporary = Join-Path ([IO.Path]::GetTempPath()) ('serverdeck-pq-public-' + [Guid]::NewGuid().ToString('N'))
    & $Publisher public $privateFile $temporary
    if ($LASTEXITCODE) { throw 'Public derivation failed' }
    $public = [Convert]::ToHexString([IO.File]::ReadAllBytes($temporary)).ToLowerInvariant()
    if ($public.Length -ne 3904) { throw 'Invalid public key bounds' }
    if ($hasPolicy) {
        & python (Join-Path $PSScriptRoot 'pq-catalog.py') check-policy --policy $Policy
        if ($LASTEXITCODE) { throw 'Existing public policy invalid' }
        $existing = Get-Content -LiteralPath $Policy -Raw | ConvertFrom-Json
        if ($existing.schema -ne 2 -or @($existing.keys | Where-Object { $_.id -ceq $KeyId -and $_.mldsa65 -ceq $public }).Count -ne 1) { throw 'Existing public root differs; refusing rotation' }
    } else {
        $source = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../lib/storage/store_manifest.dart') -Raw
        $format = [regex]::Match($source, 'const currentStorageFormat = ([0-9]+);')
        if (!$format.Success) { throw 'Missing storage format' }
        $policyObject = [ordered]@{
            schema = 2; endpoint = 'https://api.github.com/repos/serverdeck-app/client/releases/latest'
            downloadHosts = @('github.com', 'release-assets.githubusercontent.com', 'objects.githubusercontent.com', 'github-releases.githubusercontent.com')
            storeFormat = [int]$format.Groups[1].Value; keys = @([ordered]@{ id = $KeyId; mldsa65 = $public })
        }
        $policyTemporary = "$Policy.$([Guid]::NewGuid().ToString('N')).tmp"
        try {
            [IO.File]::WriteAllText($policyTemporary, (($policyObject | ConvertTo-Json -Depth 5) + "`n"), [Text.UTF8Encoding]::new($false))
            [IO.File]::Move($policyTemporary, $Policy, $false)
        } finally { if (Test-Path -LiteralPath $policyTemporary) { Remove-Item -LiteralPath $policyTemporary } }
    }
    Write-Output 'PQ publisher provisioned; original legacy trust preserved. No assets published.'
} catch {
    [Console]::Error.WriteLine('PQ provisioning failed. Check protected local ownership, publisher build, matching immutable policy, or explicit -RecoverExistingSeed for interrupted provisioning. No trust replacement performed.')
    exit 1
} finally {
    if ($seed) { [Array]::Clear($seed) }
    if ($temporary -and (Test-Path -LiteralPath $temporary)) { Remove-Item -LiteralPath $temporary }
    if ($lock) { $lock.Dispose() }
}
