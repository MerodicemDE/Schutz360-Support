# Schutz360 Support

Schutz360 Support is a modified distribution of RustDesk, released under the GNU Affero General Public License v3.0. Original copyright notices and the full license in [LICENCE](LICENCE) are retained. The modified user interface, platform branding, server defaults and release automation were changed by Schutz360 in December 2026.

The corresponding source includes this repository at the release tag, its recursively pinned submodules and the build scripts in .github. Clone recursively; the automatically generated GitHub source archive alone does not include submodule contents.

## Builds and distribution

The public release tag identifies the source commit. The build jobs apply .github/scripts/schutz360-brand.py with the deployment's public host and public server identity key. The logo source is verified against the SHA-256 digest in that script. The Flutter and vcpkg versions are pinned by the workflows. The Android release APKs use the repository owner's persistent signing key. macOS test distributions use inside-out ad-hoc signing and are not Apple-notarized. Windows builds may lack trusted Authenticode signatures.

Updating .github/schutz360-release-version to a new version on master triggers the platform build jobs and stages assets matching the release source in a draft. The release workflow mode publish-approved requires all nine platform files to be present in the draft; the operator must test them before selecting it. Never overwrite a release tag. The website reads the latest public GitHub release. Existing installed clients are not silently replaced by this release process.

This is an independently modified distribution; not an official release or endorsement by RustDesk.
