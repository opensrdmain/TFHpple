// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "TFHpple",
    products: [
        .library(name: "TFHpple", targets: ["TFHpple"]),
    ],
    targets: [
        // 对外的头在 include/;XPathQuery.h 是实现细节,靠 headerSearchPath 让 include/ 外的引号 import 找得到。
        .target(
            name: "TFHpple",
            publicHeadersPath: "include",
            cSettings: [.headerSearchPath(".")],
            linkerSettings: [.linkedLibrary("xml2")]
        ),
    ]
)
