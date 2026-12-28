$ErrorActionPreference = 'Stop'
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ServerDeck\codex-connect'
$exe = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Programs\ServerDeck\ServerDeck.exe'
$request = Join-Path $root ('ask-' + [Guid]::NewGuid().ToString('N'))
$reply = $request + '.reply'
try {
    if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'missing' }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    try {
        [IO.File]::Open($request, 'CreateNew', 'Write', 'None').Dispose()
        while ($timer.Elapsed.TotalSeconds -lt 80) {
            [IO.File]::SetLastWriteTimeUtc($request, [DateTime]::UtcNow)
            if ([IO.File]::Exists($reply)) {
                $id = [IO.File]::ReadAllText($reply)
                break
            }
            Start-Sleep -Milliseconds 400
        }
    } finally {
        [IO.File]::Delete($request)
        [IO.File]::Delete($reply)
    }
    if ($id.Length -ne 36 -or $id -cnotmatch '^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$') { throw 'denied' }
    # Keep the original stdio handles. PowerShell pipelines transcode MCP frames.
    $info = [Diagnostics.ProcessStartInfo]::new($exe, ('--mcp-stdio --client ' + $id))
    $info.UseShellExecute = $false
    $bridge = [Diagnostics.Process]::Start($info)
    $bridge.WaitForExit()
    exit $bridge.ExitCode
} catch {
    [Console]::Error.WriteLine('ServerDeck: open the desktop app and approve Codex access. Check MCP settings.')
    exit 1
}
