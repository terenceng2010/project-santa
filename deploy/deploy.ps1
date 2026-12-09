# Exports the web build and the server pack, uploads both to the VPS and restarts the game server.
# Usage (PowerShell, from the project folder):
#   .\deploy\deploy.ps1 -Server you@your-vps
# Needs OpenSSH (built into Windows 10/11) and SSH access with sudo on the VPS.
param(
	[Parameter(Mandatory = $true)][string]$Server,
	[string]$Godot = "C:\software\Godot_v4.7.2-stable_win64_console.exe"
)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent

New-Item -ItemType Directory -Force "$root\build\web", "$root\build\server" | Out-Null
& $Godot --headless --path $root --export-release "Web" "$root\build\web\index.html"
if ($LASTEXITCODE -ne 0) { throw "Web export failed" }
& $Godot --headless --path $root --export-pack "Linux Server" "$root\build\server\ProjectSanta.pck"
if ($LASTEXITCODE -ne 0) { throw "Server export failed" }

$tgz = Join-Path $env:TEMP "santa-web.tgz"
tar -czf $tgz -C "$root\build\web" .
scp $tgz "$root\build\server\ProjectSanta.pck" "${Server}:/tmp/"
if ($LASTEXITCODE -ne 0) { throw "Upload failed" }
ssh -t $Server "sudo /opt/project-santa/install-update.sh"
