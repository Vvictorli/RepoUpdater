import Foundation

/// 只读取 appcast 元数据，不执行 feed 中的 HTML、脚本或外部实体。
final class SparkleAppcastParser: NSObject, XMLParserDelegate {
    private var path: [String] = []
    private var text = ""
    private var item: Item?
    private var items: [Item] = []

    static func release(from data: Data, feedURL: URL, installedBuild: String?) throws -> ReleaseInfo {
        let source = String(decoding: data, as: UTF8.self)
        guard !source.contains("<!DOCTYPE"), !source.contains("<!ENTITY") else { throw SparkleError.invalidFeed }
        let delegate = SparkleAppcastParser()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { throw SparkleError.invalidFeed }
        let releases = delegate.items.compactMap { $0.release(feedURL: feedURL, installedBuild: installedBuild) }
        guard let newest = releases.max(by: {
            let order = VersionComparator.compare($0.sparkleBuildVersion ?? $0.version, $1.sparkleBuildVersion ?? $1.version)
            if let order, order != .orderedSame { return order == .orderedAscending }
            return VersionComparator.isNewer($1.version, than: $0.version)
        }) else { throw SparkleError.noCompatibleRelease }
        return newest
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let name = Self.localName(elementName)
        if name == "item", path.last == "channel" { item = Item() }
        if name == "enclosure", path.last == "item", attributes["sparkle:deltaFrom"] == nil {
            item?.enclosures.append(attributes)
        }
        path.append(name)
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        text += String(decoding: CDATABlock, as: UTF8.self)
    }

    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        parser.abortParsing()
    }

    func parser(_ parser: XMLParser, foundExternalEntityDeclarationWithName name: String,
                publicID: String?, systemID: String?) {
        parser.abortParsing()
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName: String?) {
        let name = Self.localName(elementName)
        path.removeLast()
        if name == "item", let item {
            items.append(item)
            self.item = nil
        } else if path.last == "item" {
            item?.values[name] = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        text = ""
    }

    private static func localName(_ name: String) -> String {
        String(name.split(separator: ":").last ?? Substring(name))
    }

    private struct Item {
        var values: [String: String] = [:]
        var enclosures: [[String: String]] = []

        func release(feedURL: URL, installedBuild: String?) -> ReleaseInfo? {
            let candidates = enclosures.filter { ($0["sparkle:os"] ?? "macos") == "macos" }
            guard let first = candidates.first,
                  let build = values["version"] ?? first["sparkle:version"], !build.isEmpty else { return nil }
            guard compatible(installedBuild: installedBuild, enclosure: first) else { return nil }
            let assets = candidates.compactMap(asset)
            guard !assets.isEmpty else { return nil }
            let version = values["shortVersionString"] ?? first["sparkle:shortVersionString"] ?? build
            let page = (values["releaseNotesLink"] ?? values["link"]).flatMap(SparkleReleaseService.secureURL)
            return ReleaseInfo(version: version, title: values["title"] ?? version,
                pageURL: page ?? feedURL, publishedAt: nil, assets: assets, sparkleBuildVersion: build)
        }

        private func compatible(installedBuild: String?, enclosure: [String: String]) -> Bool {
            guard (values["channel"] ?? "").isEmpty else { return false }
            let os = ProcessInfo.processInfo.operatingSystemVersion
            let current = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
            if let minimum = values["minimumSystemVersion"] ?? enclosure["sparkle:minimumSystemVersion"],
               VersionComparator.isNewer(minimum, than: current) { return false }
            if let maximum = values["maximumSystemVersion"] ?? enclosure["sparkle:maximumSystemVersion"],
               VersionComparator.isNewer(current, than: maximum) { return false }
            if let minimum = values["minimumUpdateVersion"] {
                guard let installedBuild, !VersionComparator.isNewer(minimum, than: installedBuild) else { return false }
            }
            if let hardware = values["hardwareRequirements"], !hardware.isEmpty {
#if arch(arm64)
                return hardware == "arm64"
#else
                return false
#endif
            }
            return true
        }

        private func asset(_ enclosure: [String: String]) -> ReleaseAsset? {
            guard enclosure["sparkle:deltaFrom"] == nil,
                  let rawURL = enclosure["url"], let url = SparkleReleaseService.secureURL(rawURL),
                  ["dmg", "zip", "pkg", "7z"].contains(url.pathExtension.lowercased()) else { return nil }
            let name = url.lastPathComponent
            let tokens = name.lowercased().split { !$0.isLetter && !$0.isNumber }
            guard !tokens.contains(where: { ["linux", "windows", "win", "win32", "win64", "ios", "android"].contains($0) }) else {
                return nil
            }
            // 未集成原应用的 Sparkle 签名/自定义安装代理，下载后由用户或原应用完成安装。
            return ReleaseAsset(name: name, downloadURL: url,
                byteCount: max(0, Int(enclosure["length"] ?? "") ?? 0), requiresManualInstallation: true)
        }
    }
}
