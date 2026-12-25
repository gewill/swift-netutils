# Releasing

How to release a new version of NetUtils. Only the maintainer releases.

## Before the Release

1. Choose the version number by [Semantic Versioning](https://semver.org). A
   release that only fixes problems increases the third number.
2. In `CHANGELOG`, rename the section `Unreleased` to `Version X.Y.Z`. Check that
   it has every change that a user of the library can notice, and that its last
   entry tells whether there are breaking changes.
3. Set the new version in the examples that show how to add the package. They
   are in `README.md` and `README.zh-CN.md`, and in `GettingStarted.md` and
   `MigratingFromUpstream.md` in `Sources/NetUtils/NetUtils.docc`.
4. Merge these changes to `master` with a pull request.

## Check the Commit

Release a commit of `master` only if all jobs of the CI workflow passed for it:

- Wait until the run for the commit is finished. Do not create the tag earlier.
- GitHub cancels the macOS job if no runner is free for some time, and shows the
  run as failed. Run the job again until it has a result.
- A commit that only changes `CHANGELOG` or `LICENSE.txt` has no run. Start one
  by hand while it is the latest commit of `master`:
  `gh workflow run ci.yml -R gewill/swift-netutils --ref master`

### Test on the Other Platforms

CI runs the tests on macOS and Linux only, and only on x86_64 processors. For
iOS, tvOS and Mac Catalyst it just builds the package. Run the tests yourself on
a Mac with Apple silicon, in a clean checkout of the commit:

```bash
swift test
```

```bash
xcodebuild test -scheme NetUtils -destination "platform=iOS Simulator,name=<simulator>"
```

```bash
xcodebuild test -scheme NetUtils -destination "platform=tvOS Simulator,name=<simulator>"
```

```bash
xcodebuild test -scheme NetUtils -destination "platform=macOS,variant=Mac Catalyst"
```

If you have an iPhone or an Apple TV, run the tests on them too. They have
interfaces that a simulator does not have. Xcode cannot run the tests of a
package on a device, because they need an app as their host:

1. Create a project outside of the repository, with an app and a unit test
   target that uses the app as its host.
2. Add the checkout as a local package, link `NetUtils` to the test target, and
   add the files in `Tests/NetUtilsTests` to that target.
3. Unlock the iPhone or wake up the Apple TV, and run the tests:
   `xcodebuild test -scheme <scheme> -destination "platform=iOS,id=<device>" DEVELOPMENT_TEAM=<team>`.
   For an Apple TV, the platform is `tvOS`.
4. Delete the app from the device.

`testEveryExampleIsCompiled` is skipped on a device, because it reads files of
the repository.

## Release

Create an annotated tag on that commit. The name of the tag is the version,
without a prefix:

```bash
git tag -a X.Y.Z -m "Version X.Y.Z" <commit>
```

Push the tag:

```bash
git push origin X.Y.Z
```

Then create a release on GitHub for the tag, with the version as its title.
Write its text from the section of `CHANGELOG`.

Do not move or delete a tag after you pushed it, and do not release the same
version again. Package managers and the Swift Package Index remember the commit
of a version. If a release has a problem, release a new version.

## After the Release

- In `.github/workflows/ci.yml`, replace the baseline of the API check with the
  new version.
- Check that the [Swift Package Index][spi] lists the new version, and that its
  builds and its documentation succeeded.

[spi]: https://swiftpackageindex.com/gewill/swift-netutils
