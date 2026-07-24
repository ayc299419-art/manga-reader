import Foundation
import SwiftUI

enum ReadingMode: String, Codable {
    case vertical
    case horizontalLeftToRight
    case horizontalRightToLeft
    
    var description: String {
        switch self {
        case .vertical: return "条漫"
        case .horizontalLeftToRight: return "翻页←左"
        case .horizontalRightToLeft: return "翻页→右"
        }
    }
    
    var isVertical: Bool {
        return self == .vertical
    }
}

struct Manga: Identifiable, Codable {
    let id: UUID
    var title: String
    var filePath: URL
    var coverImage: Data?
    var lastReadPage: Int
    var lastReadDate: Date
    var totalPages: Int
    var readingMode: ReadingMode
    var isFavorite: Bool
    
    var isFileMissing: Bool {
        return !FileManager.default.fileExists(atPath: filePath.path)
    }
    
    init(title: String, filePath: URL, coverImage: Data? = nil, totalPages: Int = 0, readingMode: ReadingMode = .vertical, isFavorite: Bool = false) {
        self.id = UUID()
        self.title = title
        self.filePath = filePath
        self.coverImage = coverImage
        self.lastReadPage = 0
        self.lastReadDate = Date()
        self.totalPages = totalPages
        self.readingMode = readingMode
        self.isFavorite = isFavorite
    }
    
    enum CodingKeys: String, CodingKey {
        case id, title, filePath, coverImage, lastReadPage, lastReadDate, totalPages, readingMode, isFavorite
    }
}

enum MangaFileType {
    case cbz
    case zip
    case cbr
    case rar
    case pdf
    case folder
    
    var description: String {
        switch self {
        case .cbz: return "CBZ"
        case .zip: return "ZIP"
        case .cbr: return "CBR"
        case .rar: return "RAR"
        case .pdf: return "PDF"
        case .folder: return "文件夹"
        }
    }
}
