# XcodesDocumentationDownloader

A CLI for downloading Apple developer documentation distributed separately from Xcode, companion to [xcodes](https://github.com/XcodesOrg/xcodes).

## Usage

### Listing available versions

```shell
XcodesDocumentationDownloader list [--variants]
```

Pass `--variants` also lists the macOS variants for each build, which requires an extra request for every build.

### Downloading a documentation build

```shell
XcodesDocumentationDownloader download <version> [--os-version <os-version>] [--directory <directory>] [--aria2 <aria2>] [--no-aria2]
```

## References & Credits

- [com.apple.MobileAsset.AppleDeveloperDocumentation (Thea Aple Wiki)](https://theapplewiki.com/wiki/Com.apple.MobileAsset.AppleDeveloperDocumentation)
- [XcodesKit](https://github.com/BoltDocs/XcodesKit)

## Legal

This is an unofficial, independent project and is not affiliated with or endorsed by Apple Inc. "Apple", "Xcode", and related marks are trademarks of Apple Inc.

This CLI tool is intended solely for downloading developer documentation distributed separately from Xcode. All copyrights and other intellectual property rights in the underlying content remain the property of Apple Inc.

Your use of this tool must comply with Apple's Terms of Use and applicable law. You are solely responsible for your use of Apple's content through this tool. Do not use it to circumvent technical measures, build permanent archives, or redistribute content.
