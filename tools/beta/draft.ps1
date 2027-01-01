# Default is entirely local. -Draft explicitly pushes one branch and creates a draft prerelease.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Package, [switch]$Draft, [switch]$CheckAccess,
      [ValidatePattern("^[a-zA-Z0-9][a-zA-Z0-9-]{0,38}$")][string]$Account)
$ErrorActionPreference = "Stop"
$dir = (Resolve-Path -LiteralPath $Package).Path
$zip = Join-Path $dir 'Vanilla-Deluxe-1.1-Windows-Beta-3.zip'
$checksum = "$zip.sha256"
$repo = 'seiiimy/VanillaDeluxeGodot'
$tag = 'v1.1.0-beta.3'
$branch = 'feature/coop-progress-newer-ds'
$notes = Join-Path $PSScriptRoot 'release_notes.md'
function Invoke-CheckedCommand {
    param([string]$Program,[string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed with exit code $LASTEXITCODE" }
}
$previousToken = $env:GH_TOKEN
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    $actual = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    if ((Get-Content -LiteralPath $checksum -Raw).Trim() -cne "$actual  $([IO.Path]::GetFileName($zip))") {
        throw 'The ZIP checksum does not match.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $root = 'Vanilla Deluxe - Newer DS Beta/'
        $expected = @('Vanilla Deluxe.exe','nsmb_core.exe','nsmb_core.windows.x86_64.dll',
            'nsmb_gfx.windows.x86_64.dll','nsmb_vk_layer.dll','recomplauncher.json',
            'Read me.txt','Changes.txt','Compatibility.txt','Verification.txt','Mobile and controllers.txt',
            'Four player tests.csv','Licenses/Font fonts.txt','Licenses/Godot Engine.txt',
            'Licenses/Graphics.txt','Licenses/LZMA2.txt','Licenses/Vanilla Deluxe.txt','Campaigns/')
        $paths = @($expected | ForEach-Object { $root + $_ })
        if ($archive.Entries.Count -ne $paths.Count -or (Compare-Object $paths $archive.Entries.FullName -CaseSensitive)) {
            throw 'Unexpected package contents. Use only the ZIP from the beta exporter.'
        }
        # A valid ZIP can still contain results from an older build.
        # A normal export followed by a new core build leaves the old ZIP intact.
        $revision = [regex]::Match((Get-Content -LiteralPath $notes -Raw), '(?m)^Build ([1-9][0-9]*)\b')
        if (!$revision.Success) { throw 'Missing beta revision in release notes.' }
        $expectedVersion = "1.1.0.$($revision.Groups[1].Value)"
        foreach ($binary in @('nsmb_core.exe','nsmb_core.windows.x86_64.dll','nsmb_gfx.windows.x86_64.dll','nsmb_vk_layer.dll')) {
            $stream = $archive.GetEntry($root + $binary).Open()
            try { $packaged = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
            finally { $stream.Dispose() }
            $source = Join-Path 'core/build' $binary
            $info = (Get-Item -LiteralPath $source).VersionInfo
            if (!$info.IsPreRelease -or $info.ProductVersion -cne $expectedVersion) {
                throw "Expected beta $expectedVersion for $binary. Rebuild before packaging."
            }
            if ($packaged -ne (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash) {
                throw "Outdated $binary in this beta. Export and verify the latest native build first."
            }
        }
        $reports = @{
            'Changes.txt' = 'release_notes.md'
            'Read me.txt' = 'COOP_PREVIEW.md'
            'Compatibility.txt' = 'NEWER_PARITY.md'
            'Verification.txt' = 'COOP_VERIFICATION.md'
            'Mobile and controllers.txt' = 'MOBILE_AND_CONTROLLERS.md'
            'Four player tests.csv' = 'NEWER_FOUR_PLAYER.csv'
        }
        foreach ($file in $reports.Keys) {
            $stream = $archive.GetEntry($root + $file).Open()
            try { $packaged = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
            finally { $stream.Dispose() }
            $source = if ($file -eq 'Changes.txt') { $notes } else { Join-Path 'docs' $reports[$file] }
            if ($packaged -ne (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash) {
                throw "Outdated $file in this beta. Rebundle the tested build with the current reports."
            }
        }
    } finally { $archive.Dispose() }
    $head = Invoke-CheckedCommand git @('rev-parse','HEAD')
    if ((Invoke-CheckedCommand git @('branch','--show-current')) -notin @($branch, 'release/windows-1.1-beta-3')) { throw 'Wrong branch.' }
    if (Invoke-CheckedCommand git @('status','--porcelain')) { throw 'Review uncommitted changes first.' }
    Write-Output "Verified $zip at $head"
    if (!$Draft -and !$CheckAccess) { Write-Output 'Local check only. Nothing sent.'; return }
    if ($Account) {
        # Resolve the requested existing login only in this process. Never
        # switch the active gh user for other shells or put a token in argv.
        $env:GH_TOKEN = Invoke-CheckedCommand gh @('auth','token','--hostname','github.com','--user',$Account)
    }
    $login = Invoke-CheckedCommand gh @('api','user','--jq','.login')
    if ($Account -and $login -ne $Account) { throw 'Requested GitHub account unavailable. No changes sent.' }
    $push = Invoke-CheckedCommand gh @('api',"repos/$repo",'--jq','.permissions.push')
    if ($push -ne 'true') { throw "GitHub CLI account $login lacks write access to $repo. Nothing was pushed." }
    Write-Output "GitHub CLI account $login reports write access to $repo."
    if (!$Draft) { Write-Output 'Access check only. No remote changes.'; return }
    $url = "https://github.com/$repo.git"
    $existing = Invoke-CheckedCommand git @('ls-remote','--tags',$url,"refs/tags/$tag")
    if ($existing) { throw 'This tag already exists. Pick a new beta number.' }
    $main = Invoke-CheckedCommand gh @('api',"repos/$repo/commits/main",'--jq','.sha')
    Invoke-CheckedCommand git @('merge-base','--is-ancestor',$main,$head)
    $objects = Invoke-CheckedCommand git @('rev-list','--objects',"$main..$head")
    if ($objects -match '(?i)\.(nds|srl|sav|xdelta|vcdiff|7z|zip|pck|pem|env|mp3|wav|ogg|flac|mid|midi)$') {
        throw 'Inspect potentially private files in the proposed branch history.'
    }
    Invoke-CheckedCommand git @('-c','credential.helper=','-c','credential.helper=!gh auth git-credential','push',$url,"${head}:refs/heads/$branch")
    Invoke-CheckedCommand gh @('release','create',$tag,$zip,$checksum,'--repo',$repo,'--target',$head,
        '--draft','--prerelease','--latest=false','--title','Vanilla Deluxe | Windows 1.1 Beta 3',
        '--notes-file',$notes)
} finally {
    if ($Account) { $env:GH_TOKEN = $previousToken }
    Pop-Location
}
