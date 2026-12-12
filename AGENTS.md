# AGENTS.md

- Keep the build direct, readable and reproducible on Linux. Prefer native distro tools and existing upstream scripts. No extra build framework or speculative abstraction.
- Before adding code, services, hooks, workflow jobs or dependencies, check that they solve a demonstrated problem. Prefer the smallest maintainable fix, and defer speculative automation. Arch is rolling; use the current HTTPS bootstrap and normal distro package verification.
- Use build.sh as the shared local and CI entry point. Keep versions and upstream source pins in packages.env or platform/versions.env.
- Keep userspace packages and platform packages independent. Compile one ARM64 kernel payload; wrap it using native DEB, RPM and Arch tools.
- Use bash with set -euo pipefail; scripts should fail on any unexpected error. Do not hide errors with pipelines or ignore missing test results.
- Keep workflow YAML to runner setup, local commands, artifacts and explicit validation. No hard-coded historical run IDs, temporary download paths or debug branches in build logic.
- Keep full upgrade tests separate from normal package output. Never release test-only versions. Do not publish unless explicitly requested.
- Do not overwrite distro-owned firmware or configuration. Preserve user boot configuration and a previous kernel with its matching modules.
- Keep README.md focused on current usage, not development logs. A successful build is not proof of hardware functionality.

## Signed distribution

- Maintain the gaokun3-userspace dependency sets in userspace.json. Bump the metapackage version when dependencies change. Keep Ubuntu and Debian builds separate. Debian and Arch use the distro sensor proxy via gaokun3-sensors-config.
- Publish immutable inputs separately. Select their digests in gaokun3/repo and test resolution, upgrades and rollback before changing a release channel. Never put signing keys in this repository.
- Keep English as the default and update Simplified Chinese counterparts together when changing documented behavior.
