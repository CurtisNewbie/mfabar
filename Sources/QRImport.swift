import CoreGraphics
import Vision

enum QRImport {
    /// The draft a QR payload describes. Only an otpauth TOTP URI counts, so a bare secret or any
    /// other URI is refused as a non-TOTP QR rather than filled in.
    static func parse(_ payload: String) -> Result<EntryDraft, ImportError> {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix(Otpauth.uriPrefix) else { return .failure(.qrNotTOTP) }
        let result = TextImport.parse(trimmed)
        if case .failure(.unrecognised) = result { return .failure(.qrNotTOTP) }
        return result
    }

    /// The first QR payload in an image: `noQRInImage` when it holds none, `imageNotReadable` when
    /// Vision cannot decode the image at all, so the sheet never blames the QR for a bad image.
    static func payload(in image: CGImage) -> Result<String, ImportError> {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        do {
            try VNImageRequestHandler(cgImage: image).perform([request])
        } catch {
            return .failure(.imageNotReadable)
        }
        guard let payload = request.results?.compactMap(\.payloadStringValue).first else {
            return .failure(.noQRInImage)
        }
        return .success(payload)
    }
}