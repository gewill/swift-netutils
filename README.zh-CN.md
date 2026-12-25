# NetUtils for Swift

[English](README.md) | 简体中文

[![CI](https://github.com/gewill/swift-netutils/actions/workflows/ci.yml/badge.svg)](https://github.com/gewill/swift-netutils/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.txt)
[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fgewill%2Fswift-netutils%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/gewill/swift-netutils)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fgewill%2Fswift-netutils%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/gewill/swift-netutils)

NetUtils 用来列出设备的网络接口，以及它们的地址和状态。它是对 BSD 函数 `getifaddrs` 的轻量 Swift 封装，支持 iOS、tvOS、macOS、Mac Catalyst 和 Linux。

```swift
import NetUtils

for interface in Interface.allInterfaces() where interface.isUp && !interface.isLoopback {
    print(interface.name, interface.family.toString(), interface.address ?? "-")
}
```

```
en0 IPv6 fe80::1
en0 IPv4 192.0.2.10
utun0 IPv6 2001:db8::1
```

> 本仓库延续已归档的 [svdo/swift-netutils][upstream]。模块名、API 和 MIT 许可证都不变，详见[从 svdo/swift-netutils 迁移](#从-svdoswift-netutils-迁移)。

- [平台要求](#平台要求)
- [安装](#安装)
- [用法](#用法)
- [属性](#属性)
- [注意事项](#注意事项)
- [文档](#文档)
- [从 svdo/swift-netutils 迁移](#从-svdoswift-netutils-迁移)

## 平台要求

| 平台 | 最低版本 | 每次改动代码时的检查 |
|---|---|---|
| iOS | 15 | 构建 |
| tvOS | 15 | 构建 |
| macOS | 12 | 构建并测试 |
| Mac Catalyst | 15 | 构建 |
| Linux（glibc） | - | 构建并测试 |

需要 Swift 5.9 或更高版本。本库没有任何依赖。

## 安装

在 Xcode 中选择 File > Add Package Dependencies，输入本仓库的 URL。如果使用 `Package.swift`，请添加这个包和它的 product：

```swift
dependencies: [
    .package(url: "https://github.com/gewill/swift-netutils", from: "4.4.1")
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "NetUtils", package: "swift-netutils")
    ])
]
```

## 用法

`Interface.allInterfaces()` 为每个地址返回一个 `Interface`。如果一个接口有一个 IPv4 地址和两个 IPv6 地址，它就会在结果中出现三次。

### 找一个可以展示的地址

结果中也包括未启用的接口和回环接口，所以需要过滤。下面的函数会找出一个适合展示给用户的 IPv4 候选地址：

```swift
func firstIPv4Candidate(in interfaces: [Interface] = Interface.allInterfaces()) -> String? {
    return interfaces
        .filter { $0.family == .ipv4 && $0.isUp && $0.isRunning }
        .filter { !$0.isLoopback && !$0.isPointToPoint && !$0.isLinkLocal }
        .compactMap { $0.address }
        .first
}
```

第二个过滤条件还排除了点对点接口，例如 VPN 的隧道。手机的蜂窝连接也可能是点对点接口，如果也需要这些地址，请去掉这个条件。符合条件的地址仍可能不止一个；如果选中哪一个很重要，请让用户选择。

### 描述所在网络

```swift
if let address = interface.address, let prefixLength = interface.prefixLength {
    print("\(address)/\(prefixLength)")
}
```

如果地址是 `192.0.2.10`，掩码是 `255.255.255.0`，输出就是 `192.0.2.10/24`。

### 在 SwiftUI 中显示接口

每个实例的 `id` 都是新的。请使用 `stableID`，这样刷新列表后各行的标识保持不变：

```swift
ForEach(interfaces, id: \.stableID) { interface in
    Text(interface.scopedAddress ?? "-")
}
```

### 按地址排序

请比较字节，因为按文本比较时 `192.0.2.10` 会排在 `192.0.2.9` 前面：

```swift
let sorted = interfaces.sorted { first, second in
    (first.addressBytes ?? []).lexicographicallyPrecedes(second.addressBytes ?? [])
}
```

## 属性

| 属性 | 含义 |
|---|---|
| **接口** | |
| `name` | 名称，例如 `en0` |
| `index` | 系统给接口的编号，查不到时为 `nil` |
| **状态** | |
| `isUp` | 接口是否已启用 |
| `isRunning` | 系统是否已为接口分配资源，不代表已经连通 |
| `isLoopback` | 是否为只能到达本机的回环接口 |
| `isPointToPoint` | 是否为点对点接口，例如隧道 |
| `supportsMulticast` | 是否支持多播 |
| **地址** | |
| `family` | `.ipv4` 或 `.ipv6` |
| `address` | 文本形式的地址，不带 zone：是 `fe80::1`，不是 `fe80::1%en0` |
| `scopedAddress` | 地址；如果是 IPv6 链路本地地址，则带上 zone：`fe80::1%en0` |
| `addressBytes` | 地址的 4 个或 16 个字节 |
| `isLinkLocal` | 地址是否属于 `169.254.0.0/16` 或 `fe80::/10` |
| **网络** | |
| `netmask` | 掩码，例如 `255.255.255.0` |
| `prefixLength` | 掩码的长度，例如 24；掩码缺失、无效或不连续时为 `nil` |
| `broadcastAddress` | IPv4 网络的广播地址；在 Linux 上可能与 `address` 相同，也可能是对端（peer）的地址 |
| `destinationAddress` | 点对点接口的对端地址，可能与 `address` 相同 |
| **标识** | |
| `id` | 每个实例都不同 |
| `stableID` | 由名称、地址族和地址组成，刷新后保持不变 |

## 注意事项

- **有地址不等于能连通。** `isUp` 和 `isRunning` 都不能说明能否连上某台服务器。在 macOS 上，没有链路的接口，`isRunning` 也可能为 true。
- **返回顺序不固定。** 如果需要固定的顺序，请自行排序。
- **`Interface` 没有实现 `Equatable`、`Hashable` 和 `Comparable`**，因为两个接口怎样才算相等，取决于你的 App。它也不是 `Sendable`，要在其他任务中使用，请复制所需的值。
- **地址可能是个人数据。** 写入日志之前，请先想想是否真的需要。`stableID` 里也包含地址，直接打印接口数组得到的文本里同样包含地址。
- **Linux 略有不同。** 例如，地址可以带有 `eth0:1` 这样的标签，这时 `name` 就是这个标签。

## 文档

[最新版本的文档](https://swiftpackageindex.com/gewill/swift-netutils/documentation/netutils)在 Swift Package Index 上，只有英文版。4.4.0 之后的版本为每个公开符号都写了文档，另有几篇文章，介绍如何选择地址、在 SwiftUI 列表中显示、编写测试、平台差异和迁移。

要阅读你所用版本的文档，请在 Xcode 中打开你的项目，选择 Product > Build Documentation。

各版本的改动见 [CHANGELOG](CHANGELOG)（英文）。

## 从 svdo/swift-netutils 迁移

把包的 URL 换成 `https://github.com/gewill/swift-netutils` 即可。原仓库的最后一个版本是 4.2.1，从 4.3.0 起的版本都在这里发布。4.2.1 的公开 API 没有删除，签名也没有改变。

如果你依赖的其他包仍在使用原仓库的 URL，Swift Package Manager 会警告 identity 冲突；如果那个包的版本要求不包含你指定的版本，依赖将无法解析，需要先更新那个包。

不同之处：

- 系统返回没有地址的条目，或者地址无法转换为文本时，`allInterfaces()` 不再崩溃。
- 在 Linux 上，`broadcastAddress` 是接口的广播地址，不再是接口自己的地址。没有配置广播地址时，它仍与接口自己的地址相同；此时如果这个地址配置了对端（peer），它就是对端的地址。
- `Interface` 增加了一些属性。如果你自己的代码已经声明了同名属性，可能需要改名。
- 需要 Swift 5.9，以及[上文](#平台要求)列出的平台版本。
- 只能通过 Swift Package Manager 安装。没有 podspec，也不支持 Carthage。

本仓库的维护者在 Apple 平台上使用这个库，Linux 支持来自原项目。

## 背景

编写这个库的时候，Swift 代码还不能导入网络接口相关的 API，因为它们没有以模块的形式提供。原作者在[一篇博客][blog-post]中介绍了解决办法。现在的 SDK 已经提供这些模块，所以本库不再需要自己的 module map。

## 许可证

NetUtils 由 Stefan van den Oord 编写，以 [MIT 许可证](LICENSE.txt)发布，copyright (c) 2015 Stefan van den Oord。

[upstream]: https://github.com/svdo/swift-netutils
[blog-post]: https://medium.com/@stefanvdoord/using-system-headers-in-swift-8731e972adfe
