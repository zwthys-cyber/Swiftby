import XCTest
@testable import Orbix

final class UpdateVersionTests: XCTestCase {
    func testOldInstalledBuildSeesNewRelease() {
        // 旧版 2.0.0（构建 16）→ 新版 2.0.<run_number>
        XCTAssertTrue(UpdateVersion.isNewer(remoteVersion: "v2.0.25", remoteBuild: 25,
                                            currentVersion: "2.0.0", currentBuild: 16))
    }

    func testSameVersionSameBuildIsNotUpdate() {
        XCTAssertFalse(UpdateVersion.isNewer(remoteVersion: "v2.0.25", remoteBuild: 25,
                                             currentVersion: "2.0.25", currentBuild: 25))
    }

    func testSameVersionHigherBuildIsUpdate() {
        XCTAssertTrue(UpdateVersion.isNewer(remoteVersion: "v2.0.25", remoteBuild: 26,
                                            currentVersion: "2.0.25", currentBuild: 25))
        XCTAssertFalse(UpdateVersion.isNewer(remoteVersion: "v2.0.25", remoteBuild: 24,
                                             currentVersion: "2.0.25", currentBuild: 25))
    }

    func testOlderRemoteIsNotUpdate() {
        XCTAssertFalse(UpdateVersion.isNewer(remoteVersion: "v2.0.9", remoteBuild: 9,
                                             currentVersion: "2.0.25", currentBuild: 25))
        // 段数不同按 0 补齐，数字而非字典序比较（10 > 9）
        XCTAssertTrue(UpdateVersion.isNewer(remoteVersion: "v2.1", remoteBuild: nil,
                                            currentVersion: "2.0.99", currentBuild: 99))
        XCTAssertTrue(UpdateVersion.isNewer(remoteVersion: "v2.0.10", remoteBuild: 10,
                                            currentVersion: "2.0.9", currentBuild: 9))
    }

    func testMissingRemoteBuildFallsBackToVersionOnly() {
        XCTAssertFalse(UpdateVersion.isNewer(remoteVersion: "v2.0.25", remoteBuild: nil,
                                             currentVersion: "2.0.25", currentBuild: 1))
        XCTAssertTrue(UpdateVersion.isNewer(remoteVersion: "v2.0.26", remoteBuild: nil,
                                            currentVersion: "2.0.25", currentBuild: 99))
    }

    func testComponentsParsing() {
        XCTAssertEqual(UpdateVersion.components(of: "v2.0.25"), [2, 0, 25])
        XCTAssertEqual(UpdateVersion.components(of: "2.0"), [2, 0])
        XCTAssertEqual(UpdateVersion.components(of: "v1.1.4-beta"), [1, 1, 4])
        XCTAssertEqual(UpdateVersion.components(of: ""), [])
    }

    func testReleaseDecodesIpaSumsAndBuild() throws {
        let json = """
        {"tag_name":"v2.0.25","body":"更新说明","html_url":"https://github.com/zwthys-cyber/Swiftby/releases/tag/v2.0.25",
         "assets":[
           {"name":"Swiftby-Orbix.ipa","size":12345,"browser_download_url":"https://example.test/Swiftby-Orbix.ipa"},
           {"name":"SHA256SUMS","size":85,"browser_download_url":"https://example.test/SHA256SUMS"}]}
        """
        let release = try JSONDecoder().decode(AppRelease.self, from: Data(json.utf8))
        XCTAssertEqual(release.buildNumber, 25)
        XCTAssertEqual(release.ipaName, "Swiftby-Orbix.ipa")
        XCTAssertEqual(release.ipaUrl, "https://example.test/Swiftby-Orbix.ipa")
        XCTAssertEqual(release.sha256SumsUrl, "https://example.test/SHA256SUMS")
    }

    func testReleaseIgnoresOtherIpaAssets() throws {
        let json = """
        {"tag_name":"v2.0.26","body":"","html_url":"https://example.test",
         "assets":[
           {"name":"Other.ipa","size":1,"browser_download_url":"https://example.test/Other.ipa"},
           {"name":"Swiftby-Orbix.ipa","size":2,"browser_download_url":"https://example.test/Swiftby-Orbix.ipa"}]}
        """
        let release = try JSONDecoder().decode(AppRelease.self, from: Data(json.utf8))
        XCTAssertEqual(release.ipaName, "Swiftby-Orbix.ipa")
        XCTAssertEqual(release.ipaUrl, "https://example.test/Swiftby-Orbix.ipa")
    }
}

final class SHA256VerifierTests: XCTestCase {
    // "abc" 的已知 SHA256
    private let abcHash = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

    func testKnownHashAndVerify() {
        XCTAssertEqual(SHA256Verifier.sha256Hex(of: Data("abc".utf8)), abcHash)
        XCTAssertTrue(SHA256Verifier.verify(data: Data("abc".utf8), expectedHash: abcHash.uppercased()))
        XCTAssertFalse(SHA256Verifier.verify(data: Data("abd".utf8), expectedHash: abcHash))
    }

    func testParseSumsPicksMatchingFile() {
        let other = String(repeating: "0", count: 64)
        let sums = "\(other)  Other.ipa\n\(abcHash)  Swiftby-Orbix.ipa\n"
        XCTAssertEqual(SHA256Verifier.expectedHash(inSums: sums, fileName: "Swiftby-Orbix.ipa"), abcHash)
        XCTAssertEqual(SHA256Verifier.expectedHash(inSums: sums, fileName: "Other.ipa"), other)
        // 多条记录且文件名对不上：不猜，返回 nil
        XCTAssertNil(SHA256Verifier.expectedHash(inSums: sums, fileName: "Missing.ipa"))
    }

    func testParseSumsSingleEntryAndBinaryMarker() {
        XCTAssertEqual(SHA256Verifier.expectedHash(inSums: "\(abcHash) *Swiftby-Orbix.ipa\n",
                                                   fileName: "Swiftby-Orbix.ipa"), abcHash)
        // 只有一条时即使文件名不同也可用（资产改名容错）
        XCTAssertEqual(SHA256Verifier.expectedHash(inSums: "\(abcHash)  Renamed.ipa\n",
                                                   fileName: "Swiftby-Orbix.ipa"), abcHash)
        XCTAssertEqual(SHA256Verifier.expectedHash(inSums: "\(abcHash.uppercased())  ./Swiftby-Orbix.ipa\n",
                                                   fileName: "Swiftby-Orbix.ipa"), abcHash)
    }

    func testParseSumsRejectsGarbage() {
        XCTAssertNil(SHA256Verifier.expectedHash(inSums: "", fileName: "Swiftby-Orbix.ipa"))
        XCTAssertNil(SHA256Verifier.expectedHash(inSums: "not a hash  Swiftby-Orbix.ipa\n",
                                                 fileName: "Swiftby-Orbix.ipa"))
        XCTAssertNil(SHA256Verifier.expectedHash(inSums: "abc123  Swiftby-Orbix.ipa\n",
                                                 fileName: "Swiftby-Orbix.ipa"))
    }

    func testVerifyFile() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("sha256-test-\(UUID().uuidString).bin")
        try Data("abc".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(try SHA256Verifier.verify(fileAt: url, expectedHash: abcHash))
        XCTAssertFalse(try SHA256Verifier.verify(fileAt: url,
                                                 expectedHash: String(repeating: "0", count: 64)))
    }
}
