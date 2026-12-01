$ErrorActionPreference = 'Stop'
$target = Join-Path $PSScriptRoot 'electron\developer-build.json'
if (Test-Path $target) { Write-Host 'Developer password already configured. Existing configuration retained.'; exit 0 }
$a = Read-Host 'Developer password (minimum 12 characters)' -AsSecureString
$b = Read-Host 'Confirm developer password' -AsSecureString
function Reveal($s) { $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s); try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) } }
$p = Reveal $a; $q = Reveal $b
try {
 if ($p.Length -lt 12 -or $p.Length -gt 1024 -or $p -cne $q) { throw 'Passwords must match and contain 12-1024 characters.' }
 # Node receives password on stdin, never as a command-line argument.
 $psi = New-Object System.Diagnostics.ProcessStartInfo
 $psi.FileName = (Get-Command node.exe -ErrorAction Stop).Source
 $psi.Arguments = '"' + (Join-Path $PSScriptRoot 'scripts\provision-developer.cjs') + '"'
 $psi.UseShellExecute = $false; $psi.RedirectStandardInput = $true
 $proc = [System.Diagnostics.Process]::Start($psi)
 $bytes = [System.Text.Encoding]::UTF8.GetBytes($p); $proc.StandardInput.BaseStream.Write($bytes,0,$bytes.Length); [Array]::Clear($bytes,0,$bytes.Length); $proc.StandardInput.Close(); $proc.WaitForExit()
 if ($proc.ExitCode -ne 0) { throw 'Developer password configuration failed.' }
} finally { $p = $null; $q = $null; $a.Dispose(); $b.Dispose() }
