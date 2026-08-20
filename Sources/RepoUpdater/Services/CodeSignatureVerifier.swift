import Foundation
import Security

enum CodeSignatureVerifier {
    static func validate(candidate: URL, replacing installed: URL) throws {
        var installedCode: SecStaticCode?
        var candidateCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(installed as CFURL, [], &installedCode) == errSecSuccess,
              SecStaticCodeCreateWithPath(candidate as CFURL, [], &candidateCode) == errSecSuccess,
              let installedCode,
              let candidateCode else {
            throw AppError.invalidCodeSignature
        }

        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(installedCode, [], &requirement) == errSecSuccess,
              let requirement else {
            throw AppError.invalidCodeSignature
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate)
        guard SecStaticCodeCheckValidity(candidateCode, flags, requirement) == errSecSuccess else {
            throw AppError.invalidCodeSignature
        }
    }
}
