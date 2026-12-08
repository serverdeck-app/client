param([Parameter(Mandatory)][string]$Destination)
# CI adapter only; do not print secret bytes or underlying exceptions.
$ErrorActionPreference = 'Stop'
$bytes = $null; $stream = $null
try {
    $encoded = $env:UPDATE_PQ_SIGNING_SEED
    if (!$encoded -or $encoded -cnotmatch '\A[A-Za-z0-9+/]{43}=\z') { throw 'Invalid seed encoding' }
    $bytes = [Convert]::FromBase64String($encoded)
    if ($bytes.Length -ne 32 -or [Convert]::ToBase64String($bytes) -cne $encoded) { throw 'Invalid seed bounds' }
    $checked = [IO.Path]::GetFullPath($Destination)
    while ($checked) {
        if ((Test-Path -LiteralPath $checked) -and ((Get-Item -LiteralPath $checked -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Reparse path rejected' }
        $checked = [IO.Path]::GetDirectoryName($checked)
    }
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl = [Security.AccessControl.FileSecurity]::new()
    $acl.SetOwner($sid); $acl.SetAccessRuleProtection($true, $false)
    foreach ($principal in @($sid, [Security.Principal.SecurityIdentifier]::new('S-1-5-18'))) {
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($principal, 'FullControl', 'Allow'))
    }
    $stream = [IO.FileSystemAclExtensions]::Create([IO.FileInfo]::new([IO.Path]::GetFullPath($Destination)), 'CreateNew', 'Write', 'None', 4096, 'WriteThrough', $acl)
    $stream.Write($bytes); $stream.Flush($true)
} catch {
    [Console]::Error.WriteLine('CI PQ seed import failed; check canonical base64 seed and exclusive protected output.')
    exit 1
} finally {
    $env:UPDATE_PQ_SIGNING_SEED = ''
    if ($bytes) { [Array]::Clear($bytes) }
    $encoded = $null
    if ($stream) { $stream.Dispose() }
}
