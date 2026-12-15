import SwiftUI
import UniformTypeIdentifiers
import DayCore

/// Portable JSON export of everything the user created.
struct ExportBundle: Codable {
    var format = "day-tracker-export"
    var version = 1
    var exportedAt = Date()
    var data: ScheduleData
    var settings: AppSettings?

    init(data: ScheduleData, settings: AppSettings?) {
        self.data = data
        self.settings = settings
    }

    func encoded() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(self)
    }

    static func decode(_ data: Data) throws -> ExportBundle {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let bundle = try dec.decode(ExportBundle.self, from: data)
        guard bundle.format == "day-tracker-export" else { throw ExportError.wrongFormat }
        return bundle
    }

    var summary: String {
        "\(data.classes.count) classes, \(data.activities.filter { !$0.isImported }.count) activities, "
            + "\(data.subEvents.count) sub-events, \(data.breaks.count) breaks"
    }
}

enum ExportError: LocalizedError {
    case wrongFormat

    var errorDescription: String? { "This file isn't a Day Tracker export." }
}

/// FileDocument wrapper so SwiftUI's `.fileExporter` can save the JSON.
struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
