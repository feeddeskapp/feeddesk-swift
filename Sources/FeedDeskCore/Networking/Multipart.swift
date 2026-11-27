import Foundation

package enum Multipart {
    package static func body(boundary: String, fields: [(name: String, value: String)], file: AttachmentUpload) -> Data {
        var data = Data()
        for field in fields {
            data.append("--\(boundary)\r\n")
            data.append("Content-Disposition: form-data; name=\"\(field.name)\"\r\n\r\n")
            data.append("\(field.value)\r\n")
        }
        data.append("--\(boundary)\r\n")
        data.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(file.fileName)\"\r\n")
        data.append("Content-Type: \(file.mimeType)\r\n\r\n")
        data.append(file.data)
        data.append("\r\n--\(boundary)--\r\n")
        return data
    }
}

private extension Data {
    mutating func append(_ string: String) {
        append(Data(string.utf8))
    }
}
