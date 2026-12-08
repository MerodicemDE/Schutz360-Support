# Schutz360 Support

Schutz360 Support is a modified distribution of RustDesk, released under the GNU Affero General Public License v3.0. Original copyright notices and the full license in [LICENCE](LICENCE) are retained. The modified user interface, platform branding, server defaults and release automation were changed by Schutz360 in December 2026.

The corresponding source includes this repository at the release tag, its recursively pinned submodules and the build scripts in .github. Clone recursively; the automatically generated GitHub source archive alone does not include submodule contents.

## Builds and distribution

The public release tag identifies the source commit. The build jobs apply .github/scripts/schutz360-brand.py with the deployment's public host and public server identity key. The logo source is verified against the SHA-256 digest in that script. The Flutter and vcpkg versions are pinned by the workflows. The Android release APKs use the repository owner's persistent signing key. macOS test distributions use inside-out ad-hoc signing and are not Apple-notarized. Windows builds may lack trusted Authenticode signatures.

Updating .github/schutz360-release-version to a new version on master triggers the platform build jobs and stages assets matching the release source in a draft. The release workflow mode publish-approved requires all nine platform files to be present in the draft; the operator must test them before selecting it. Never overwrite a release tag. The website reads the latest public GitHub release. Existing installed clients are not silently replaced by this release process.

This is an independently modified distribution; not an official release or endorsement by RustDesk.

## Client updates

Starting with v1.1.1, the GUI checks the fixed Schutz360 GitHub release endpoint on startup and every 24 hours while open (opt-out in settings). The update panel rejects drafts, pre-releases and noncanonical release URLs, and offers only existing published platform assets after the user selects the appropriate architecture. It opens the official asset in the browser. The customer or authorized administrator must install it; no unsigned executable is automatically run and no operating-system security setting is changed. Existing v1.0.0 installations need a one-time manual upgrade. The upstream verified updater and trust keys remain unchanged. Trusted Windows codesigning and Apple notarization are deferred; the existing persistent Android signing key is retained. Silent installation, rollback, and preservation of IDs and credentials across upgrades require platform-specific tests before any unattended rollout.

## v1.1.2 repair candidate

The Windows installer now renames the copied runner to the branded executable name before registering shortcuts and services. A targeted regression test is required in both Windows build workflows. v1.0.0 remains the stable download while the repair candidate is built and tested. macOS ad-hoc signing does not replace Developer ID notarization; Gatekeeper can still warn or block first launch.
