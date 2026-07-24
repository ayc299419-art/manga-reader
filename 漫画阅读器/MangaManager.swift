import Foundation
import SwiftUI
import PDFKit
import AppKit

class MangaManager: ObservableObject {
    static let shared = MangaManager()
    
    @Published var mangaList: [Manga] = []
    @Published var selectedManga: Manga?
    @Published var currentImageURLs: [URL] = []
    @Published var currentPage: Int = 0
    @Published var readingMode: ReadingMode = .vertical
    @Published var showPageIndicator: Bool = false
    
    var isVerticalMode: Bool {
        return readingMode == .vertical
    }
    
    var isRightToLeft: Bool {
        return readingMode == .horizontalRightToLeft
    }
    
    private let saveKey = "SavedMangaList"
    private var pageIndicatorTimer: Timer?
    
    init() {
        loadMangaList()
    }
    
    // MARK: - Manga Management
    
    func addManga(from url: URL) {
        let isDuplicate = mangaList.contains { existing in
            existing.filePath.standardizedFileURL.path == url.standardizedFileURL.path
        }
        guard !isDuplicate else { return }
        
        var coverImage: Data?
        var totalPages: Int = 0
        let isDirectory = isDirectoryURL(url)
        
        if isDirectory {
            let imageFiles = getSortedImages(in: url)
            totalPages = imageFiles.count
            if let first = imageFiles.first {
                coverImage = loadThumbData(from: first)
            }
        } else {
            guard let fileType = getFileType(url) else { return }
            if fileType == .pdf {
                totalPages = getPDFPageCount(url: url)
                coverImage = getPDFCover(url: url)
            } else {
                guard let tempDir = unpackArchive(from: url, type: fileType) else { return }
                let imageFiles = getSortedImages(in: tempDir)
                totalPages = imageFiles.count
                if let first = imageFiles.first {
                    coverImage = loadThumbData(from: first)
                }
            }
        }
        
        let manga = Manga(
            title: url.deletingPathExtension().lastPathComponent,
            filePath: url,
            coverImage: coverImage,
            totalPages: totalPages
        )
        
        DispatchQueue.main.async {
            self.mangaList.append(manga)
            self.saveMangaList()
        }
    }
    
    func openManga(_ manga: Manga) {
        selectedManga = manga
        currentPage = manga.lastReadPage
        readingMode = manga.readingMode
        loadURLs(for: manga)
    }
    
    func closeManga() {
        if let manga = selectedManga, var updatedManga = mangaList.first(where: { $0.id == manga.id }) {
            updatedManga.lastReadPage = currentPage
            updatedManga.lastReadDate = Date()
            updatedManga.readingMode = readingMode
            if let index = mangaList.firstIndex(where: { $0.id == manga.id }) {
                mangaList[index] = updatedManga
                saveMangaList()
            }
        }
        selectedManga = nil
        currentImageURLs = []
        currentPage = 0
    }
    
    func removeManga(_ manga: Manga) {
        mangaList.removeAll { $0.id == manga.id }
        saveMangaList()
    }
    
    func toggleFavorite(_ manga: Manga) {
        if let index = mangaList.firstIndex(where: { $0.id == manga.id }) {
            mangaList[index].isFavorite.toggle()
            saveMangaList()
        }
    }
    
    func deleteManga(_ manga: Manga) -> Bool {
        var success = true
        
        if FileManager.default.fileExists(atPath: manga.filePath.path) {
            do {
                var trashedURL: NSURL?
                try FileManager.default.trashItem(at: manga.filePath, resultingItemURL: &trashedURL)
            } catch {
                success = false
            }
        }
        
        mangaList.removeAll { $0.id == manga.id }
        saveMangaList()
        return success
    }
    
    func updateProgress(page: Int) {
        guard page >= 0, page < currentImageURLs.count else { return }
        currentPage = page
        showPageIndicator = true
        pageIndicatorTimer?.invalidate()
        pageIndicatorTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                self?.showPageIndicator = false
            }
        }
        if var manga = selectedManga, let index = mangaList.firstIndex(where: { $0.id == manga.id }) {
            manga.lastReadPage = page
            manga.lastReadDate = Date()
            mangaList[index] = manga
            saveMangaList()
        }
    }
    
    func setReadingMode(_ mode: ReadingMode) {
        readingMode = mode
        if var manga = selectedManga, let index = mangaList.firstIndex(where: { $0.id == manga.id }) {
            manga.readingMode = mode
            mangaList[index] = manga
            saveMangaList()
        }
    }
    
    func toggleReadingMode() {
        if readingMode == .vertical {
            setReadingMode(.horizontalLeftToRight)
        } else {
            setReadingMode(.vertical)
        }
    }
    
    func nextPage() {
        switch readingMode {
        case .horizontalLeftToRight:
            if currentPage < currentImageURLs.count - 1 {
                updateProgress(page: currentPage + 1)
            }
        case .horizontalRightToLeft:
            if currentPage > 0 {
                updateProgress(page: currentPage - 1)
            }
        case .vertical:
            break
        }
    }
    
    func previousPage() {
        switch readingMode {
        case .horizontalLeftToRight:
            if currentPage > 0 {
                updateProgress(page: currentPage - 1)
            }
        case .horizontalRightToLeft:
            if currentPage < currentImageURLs.count - 1 {
                updateProgress(page: currentPage + 1)
            }
        case .vertical:
            break
        }
    }
    
    func scrollUp() {
        if readingMode == .vertical && currentPage > 0 {
            updateProgress(page: currentPage - 1)
        }
    }
    
    func scrollDown() {
        if readingMode == .vertical && currentPage < currentImageURLs.count - 1 {
            updateProgress(page: currentPage + 1)
        }
    }
    
    func loadImage(at index: Int) -> NSImage? {
        guard index >= 0, index < currentImageURLs.count else { return nil }
        let url = currentImageURLs[index]
        return NSImage(contentsOf: url)
    }
    
    // MARK: - Private
    
    private func isDirectoryURL(_ url: URL) -> Bool {
        if url.hasDirectoryPath {
            return true
        }
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) {
            return isDir.boolValue
        }
        return false
    }
    
    private func loadURLs(for manga: Manga) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var urls: [URL] = []
            
            let isDirectory = self.isDirectoryURL(manga.filePath)
            
            if isDirectory {
                urls = self.getSortedImages(in: manga.filePath)
            } else if let fileType = self.getFileType(manga.filePath) {
                if fileType == .pdf {
                    if let doc = PDFDocument(url: manga.filePath) {
                        for i in 0..<doc.pageCount {
                            if let page = doc.page(at: i) {
                                let thumb = page.thumbnail(of: CGSize(width: 1200, height: 1600), for: .mediaBox)
                                let tmpURL = FileManager.default.temporaryDirectory
                                    .appendingPathComponent("pdf_\(UUID().uuidString).png")
                                if let tiff = thumb.tiffRepresentation,
                                   let rep = NSBitmapImageRep(data: tiff),
                                   let png = rep.representation(using: .png, properties: [:]) {
                                    try? png.write(to: tmpURL)
                                    urls.append(tmpURL)
                                }
                            }
                        }
                    }
                } else if let tempDir = self.unpackArchive(from: manga.filePath, type: fileType) {
                    urls = self.getSortedImages(in: tempDir)
                }
            }
            
            DispatchQueue.main.async {
                self.currentImageURLs = urls
            }
        }
    }
    
    private func loadThumbData(from url: URL) -> Data? {
        guard let img = NSImage(contentsOf: url) else { return nil }
        let thumbSize = NSSize(width: 300, height: 400)
        img.size = thumbSize
        guard let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        return png
    }
    
    private func unpackArchive(from url: URL, type: MangaFileType) -> URL? {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("manga_\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        
        switch type {
        case .cbz, .zip:
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            task.arguments = ["-xk", url.path, tempDir.path]
            do { try task.run(); task.waitUntilExit() } catch { return nil }
            guard task.terminationStatus == 0 else { return nil }
            
            let innerDirs = (try? FileManager.default.contentsOfDirectory(
                at: tempDir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
            ))?.filter { $0.hasDirectoryPath } ?? []
            
            if innerDirs.count == 1 {
                return innerDirs.first
            }
            return tempDir
            
        case .cbr, .rar:
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            task.arguments = ["-xk", url.path, tempDir.path]
            do { try task.run(); task.waitUntilExit() } catch { return nil }
            guard task.terminationStatus == 0 else { return nil }
            return tempDir
            
        case .pdf, .folder:
            return nil
        }
    }
    
    private func getPDFPageCount(url: URL) -> Int {
        PDFDocument(url: url)?.pageCount ?? 0
    }
    
    private func getPDFCover(url: URL) -> Data? {
        guard let doc = PDFDocument(url: url),
              let page = doc.page(at: 0) else { return nil }
        let thumb = page.thumbnail(of: CGSize(width: 300, height: 400), for: .mediaBox)
        guard let tiff = thumb.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        return png
    }
    
    private func getSortedImages(in directory: URL) -> [URL] {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else { return [] }
        
        let imageExts: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "tiff", "bmp"]
        return contents
            .filter { imageExts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }
    
    private func getFileType(_ url: URL) -> MangaFileType? {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "cbz": return .cbz
        case "zip": return .zip
        case "cbr": return .cbr
        case "rar": return .rar
        case "pdf": return .pdf
        default:
            return nil
        }
    }
    
    private func loadMangaList() {
        if let data = UserDefaults.standard.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([Manga].self, from: data) {
            mangaList = decoded
        }
    }
    
    private func saveMangaList() {
        if let encoded = try? JSONEncoder().encode(mangaList) {
            UserDefaults.standard.set(encoded, forKey: saveKey)
        }
    }
}
