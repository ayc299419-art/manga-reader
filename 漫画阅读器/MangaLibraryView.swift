import SwiftUI

struct MangaLibraryView: View {
    @ObservedObject var mangaManager: MangaManager
    @State private var sortByReadingTime = true
    @State private var showDeleteAlert = false
    @State private var mangaToDelete: Manga?
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("漫画阅读器")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                
                Spacer()
                
                Picker("排序", selection: $sortByReadingTime) {
                    Text("按阅读时间").tag(true)
                    Text("按名称").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
                
                Button(action: {
                    NSApp.keyWindow?.toggleFullScreen(nil)
                }) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.body)
                        .foregroundColor(.white)
                }
                .buttonStyle(.plain)
            }
            .padding()
            
            Divider().background(Color.white.opacity(0.2))
            
            if mangaManager.mangaList.isEmpty {
                VStack(spacing: 20) {
                    Image(systemName: "book.closed")
                        .font(.system(size: 80))
                        .foregroundColor(.gray)
                    
                    Text("拖拽漫画到这里")
                        .font(.title2)
                        .foregroundColor(.gray)
                    
                    Text("支持 CBZ、ZIP、CBR、RAR、PDF 和图片文件夹")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [
                        GridItem(.adaptive(minimum: 150, maximum: 200), spacing: 20)
                    ], spacing: 20) {
                        ForEach(sortedMangaList) { manga in
                            MangaCardView(manga: manga, mangaManager: mangaManager, onDelete: {
                                mangaToDelete = manga
                                showDeleteAlert = true
                            })
                        }
                    }
                    .padding()
                }
            }
        }
        .background(Color(red: 0.12, green: 0.12, blue: 0.15))
        .alert("确认删除", isPresented: $showDeleteAlert) {
            Button("取消", role: .cancel) { }
            Button("删除", role: .destructive) {
                if let manga = mangaToDelete {
                    _ = mangaManager.deleteManga(manga)
                }
            }
        } message: {
            if let manga = mangaToDelete {
                Text("确定要删除「\(manga.title)」吗？\n原文件也会被删除，此操作不可撤销。")
            }
        }
    }
    
    private var sortedMangaList: [Manga] {
        let favorites = mangaManager.mangaList.filter { $0.isFavorite }
        let nonFavorites = mangaManager.mangaList.filter { !$0.isFavorite }
        
        let sortedFavorites: [Manga]
        let sortedNonFavorites: [Manga]
        
        if sortByReadingTime {
            sortedFavorites = favorites.sorted { $0.lastReadDate > $1.lastReadDate }
            sortedNonFavorites = nonFavorites.sorted { $0.lastReadDate > $1.lastReadDate }
        } else {
            sortedFavorites = favorites.sorted { $0.title < $1.title }
            sortedNonFavorites = nonFavorites.sorted { $0.title < $1.title }
        }
        
        return sortedFavorites + sortedNonFavorites
    }
}

struct MangaCardView: View {
    let manga: Manga
    @ObservedObject var mangaManager: MangaManager
    let onDelete: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                if manga.isFileMissing {
                    Rectangle()
                        .fill(Color.gray.opacity(0.5))
                        .frame(height: 200)
                        .cornerRadius(8)
                        .overlay(
                            VStack {
                                Image(systemName: "exclamationmark.triangle")
                                    .font(.largeTitle)
                                    .foregroundColor(.gray)
                                Text("文件已丢失")
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                            }
                        )
                } else if let coverData = manga.coverImage, let nsImage = NSImage(data: coverData) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 200)
                        .cornerRadius(8)
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 200)
                        .cornerRadius(8)
                        .overlay(
                            VStack {
                                Image(systemName: "book.closed")
                                    .font(.largeTitle)
                                    .foregroundColor(.gray)
                                Text(manga.title)
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                            }
                        )
                }
                
                VStack {
                    HStack {
                        if manga.isFavorite {
                            Image(systemName: "heart.fill")
                                .foregroundColor(.red)
                                .font(.caption)
                        }
                        Spacer()
                        if manga.lastReadPage > 0 {
                            Text("\(manga.lastReadPage)/\(manga.totalPages)")
                                .font(.caption)
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.black.opacity(0.7))
                                .cornerRadius(4)
                        }
                    }
                    Spacer()
                }
                .padding(8)
            }
            
            Text(manga.title)
                .font(.caption)
                .foregroundColor(manga.isFileMissing ? .gray : .white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 30)
        }
        .opacity(manga.isFileMissing ? 0.6 : 1.0)
        .onTapGesture {
            if !manga.isFileMissing {
                mangaManager.openManga(manga)
            }
        }
        .contextMenu {
            if !manga.isFileMissing {
                Button("打开") {
                    mangaManager.openManga(manga)
                }
            }
            
            Divider()
            
            Button(action: {
                mangaManager.toggleFavorite(manga)
            }) {
                Text(manga.isFavorite ? "取消收藏" : "收藏")
            }
            
            Divider()
            
            Button("从书架移除", role: .destructive) {
                mangaManager.removeManga(manga)
            }
            
            Button("删除原文件", role: .destructive) {
                onDelete()
            }
        }
    }
}
