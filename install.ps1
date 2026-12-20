$ErrorActionPreference = "Stop"

$repo = "sneedragon/7cli"
$dest = Join-Path $env:LOCALAPPDATA "7cli"
$binDir = Join-Path $dest "bin"

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
  Write-Error "7cli requires Node.js 20 or newer (https://nodejs.org)."
  exit 1
}

$major = [int](node -p "process.versions.node.split('.')[0]")
if ($major -lt 20) {
  Write-Error "7cli requires Node.js 20+."
  exit 1
}

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("7cli-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
  $tgz = Join-Path $tmp "7cli.tar.gz"
  Write-Host "Downloading 7cli..."
  Invoke-WebRequest -Uri "https://github.com/$repo/releases/latest/download/7cli.tar.gz" -OutFile $tgz
  if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
  New-Item -ItemType Directory -Path $dest | Out-Null
  tar -xzf $tgz -C $dest

  $cmd = "@echo off`r`nnode `"%~dp07cli.mjs`" %*`r`n"
  Set-Content -Path (Join-Path $binDir "7cli.cmd") -Value $cmd -Encoding ASCII

  $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
  if (-not $userPath -or -not ($userPath.Split(";") -contains $binDir)) {
    [Environment]::SetEnvironmentVariable("Path", ($userPath.TrimEnd(";") + ";" + $binDir).TrimStart(";"), "User")
    Write-Host "Added $binDir to your User PATH (reopen your terminal, then run: 7cli)"
  } else {
    Write-Host "Installed 7cli. Run: 7cli"
  }
} finally {
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
