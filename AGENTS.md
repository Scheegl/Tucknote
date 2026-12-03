# Tucknote

## Release workflow

When the user asks to ship a change to GitHub or publish a version, carry the release through to a verified GitHub Release in the same task.

1. Check the version and build number in `Info.plist`. Update the README for user-visible changes and write release notes with installation instructions.
2. Run `./build.sh`, `./Tools/test.sh`, `git diff --check`, and the repository's secret scan. Review the staged files before committing.
3. Push a release branch, open a pull request, and wait for GitHub's build and test check. Resolve failed checks before merging. Keep branch protection in place.
4. Tag the merged commit and publish a stable release. Use the signed release workflow in `Tools/RELEASING.md` when signing is configured. Otherwise publish a source release and explain how to build it.
5. Verify the public release URL, tag, and any assets. Report what people can install and how.
