# Windows 1.1 Beta 3 release guide

This guide is for a tester prerelease of the optional Newer DS campaign. A campaign-complete launch still needs full four-player route, boss, secret, graphics and audio checks. There is no signed mobile build.

## Check locally

Run in PowerShell from the VanillaCoop working tree. Keep stable installs and the separate private play folder out of the release.

```powershell
$revision = [regex]::Match((Get-Content tools/beta/release_notes.md -Raw), '(?m)^Build ([1-9][0-9]*)\b')
if (!$revision.Success) { throw 'Missing beta revision in release notes.' }
$package = (Resolve-Path "..\VanillaCoop-lab\beta$($revision.Groups[1].Value)").Path
.\tools\beta\draft.ps1 -Package $package
```

The default check stays local. It verifies the ZIP checksum, the exact list of files, the four native files and their prerelease versions, all five reports and the bundled release notes against the checkout, a clean checkout and the beta branch. Review the source changes in the branch before sharing. Only upload the Windows ZIP and its checksum. Never upload the lab directory, website sources to the game repo, the ROM, a mounted image, a patch, custom models, personal saves, test profiles or anything from Play Newer DS Beta.

## Check a clean Windows install

Run the following test with the ZIP, base game, offline archive and known-good patched image. The test extracts to a private temporary directory and runs the packaged executable headlessly with isolated saves. It checks automatic discovery, native patching, refusal of a damaged archive, reloading a patched image, explicit archive selection and restarting without installation arguments. It compares all three input files before and after testing. Requires Python 3.11 or newer.

```powershell
py -3.12 -I tools/beta/check_install.py "$package/Vanilla-Deluxe-1.1-Windows-Beta-3.zip" $env:VD_ROM $env:VD_ARCHIVE $env:VD_PATCHED
```

## Send a draft to GitHub

Run this only when ready to make the source branch visible. You need push and release access to seiiimy/VanillaDeluxeGodot. The CLI and GitHub app can have different permissions. Use the read-only access check below before preparing a draft. If the CLI account has read access only, a maintainer with write access must run the draft step from the verified checkout. If the release account is already signed in, use -Account with its login. The examples below use Hero88go for this command only and leave the active GitHub CLI account unchanged. The draft step also stops if the latest main is missing.

```powershell
gh auth status
.\tools\beta\draft.ps1 -Package $package -Account Hero88go -CheckAccess
if (!$?) { throw 'Release access check failed' }
.\tools\beta\draft.ps1 -Package $package -Account Hero88go -Draft
```

This checks for a tag collision and scans branch history for private file extensions. It pushes only the current commit to feature/coop-progress-newer-ds at the explicit GitHub URL. The checkout's origin points to another local working tree. The script leaves origin and main alone. A rejected push should be reviewed before retrying. Avoid force pushing.

The script prepares a [draft prerelease](https://cli.github.com/manual/gh_release_create) named Vanilla Deluxe | Windows 1.1 Beta 3 at v1.1.0-beta.3. Open [Releases](https://github.com/seiiimy/VanillaDeluxeGodot/releases), review the commit, limitations and both attachments. Confirm **Set as a pre-release** is checked and **Set as the latest release** is off. Publish the draft when ready for testers. Confirm [the stable link](https://github.com/seiiimy/VanillaDeluxeGodot/releases/latest) still points to the stable build. A draft alone cannot be downloaded by ordinary players.

## Update the site separately

Set VD_SITE to the local site candidate. Compare it with the currently maintained site before deploying. The cached live home page differs from that local candidate. Use the newest complete source, including its assets and redirects. Carry this change into its generator if the home page is regenerated. The staging command never changes the source directory.

```powershell
$site = (Resolve-Path -LiteralPath $env:VD_SITE -ErrorAction Stop).Path
$stage = '..\VanillaCoop-lab\site-release-beta3'
$zip = Join-Path $package 'Vanilla-Deluxe-1.1-Windows-Beta-3.zip'
py -3.12 -I tools\beta\stage_site.py $site $stage --published $zip
if ($LASTEXITCODE) { throw 'Staging failed' }
npx wrangler pages deploy $stage --project-name vanilla-deluxe-look --branch newer-beta
```

The published check was tested locally with simulated release data. It verifies the public prerelease, tag, asset URL and SHA-256 from GitHub. Without --published, the page displays a pending notice. Use a fresh output folder each time. The homepage adds a Windows Beta link under Up next. The stable banner and data.json remain unchanged.

Local headless checks found no horizontal overflow at 390 and 1280 pixels in either the pending or simulated download layout. Use the [Cloudflare Pages preview](https://developers.cloudflare.com/pages/get-started/direct-upload/) to check the home page, stable download and /beta/ at phone and desktop widths. Test a fresh ZIP download and setup. If Pages uses Git integration, deploy the same two changes through its connected source repository. For direct upload, verify the project's production branch in Cloudflare and deploy the reviewed directory again with that branch in place of newer-beta. Keep the previous deployment for rollback. Never deploy a directory containing just the beta page over the whole site.

## Rebuild

Start the newest paragraph in tools/beta/release_notes.md with `Build N`, where N is the new numeric revision. Rebuild core.lib and run `python -I core/ext/build.py --newer-beta` and `python -I core/ext/nv/build.py --newer-beta` from the same checkout. All four native binaries receive the Windows prerelease flag and version 1.1.0.N. Ordinary builds still use tools/package/VERSION.

The graphics build needs the Vulkan headers pinned in `core/ext/nv/versions.json`. Supply `core/build/nsmb_vk_layer.dll` from this build. The exporter checks the game and graphics revisions, then compares all four staged binaries before bundling.

After the native checks in COOP_VERIFICATION.md, set VD_ROM to the original US file and use an empty output directory. Run tools/package/export_newer_beta.py with the Godot editor, matching Windows x64 template, nsmb_vk_layer.dll and output directory as four positional arguments. Repeat with --bundle after checking the packaged game and updating the reports. The script writes separate test and player folders. Only the ZIP and checksum go to GitHub.
