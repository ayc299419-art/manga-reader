import SwiftUI
import AppKit

// 滚动偏移量偏好键（用于计算当前页码）
struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// 阅读模式菜单组件
struct ReadingModeMenu: View {
    @ObservedObject var mangaManager: MangaManager
    
    var body: some View {
        Menu {
            Button(action: {
                mangaManager.setReadingMode(.vertical)
            }) {
                HStack {
                    Text("条漫（上下）")
                    if mangaManager.isVerticalMode {
                        Image(systemName: "checkmark")
                    }
                }
            }
            
            Button(action: {
                mangaManager.setReadingMode(.horizontalLeftToRight)
            }) {
                HStack {
                    Text("翻页（←左）")
                    if !mangaManager.isVerticalMode && !mangaManager.isRightToLeft {
                        Image(systemName: "checkmark")
                    }
                }
            }
            
            Button(action: {
                mangaManager.setReadingMode(.horizontalRightToLeft)
            }) {
                HStack {
                    Text("翻页（→右）")
                    if !mangaManager.isVerticalMode && mangaManager.isRightToLeft {
                        Image(systemName: "checkmark")
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(mangaManager.isVerticalMode ? "条漫" : (mangaManager.isRightToLeft ? "翻页→右" : "翻页←左"))
                    .font(.body)
                    .foregroundColor(.white)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.2))
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}

// 图片加载组件（懒加载）
struct MangaImageLoader: View {
    let url: URL
    let maxWidth: CGFloat
    @State private var image: NSImage?
    @State private var loadTask: Task<Void, Never>?
    
    var body: some View {
        Group {
            if let img = image {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: maxWidth)
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 300)
                    .overlay(ProgressView())
            }
        }
        .onAppear {
            loadImage()
        }
        .onChange(of: url) { _, _ in
            image = nil
            loadImage()
        }
        .onDisappear {
            loadTask?.cancel()
        }
    }
    
    private func loadImage() {
        loadTask?.cancel()
        loadTask = Task {
            if let loaded = NSImage(contentsOf: url) {
                if !Task.isCancelled {
                    await MainActor.run {
                        self.image = loaded
                    }
                }
            }
        }
    }
}

// MARK: - 主阅读视图
struct MangaReaderView: View {
    @ObservedObject var mangaManager: MangaManager
    
    @State private var showControls = false
    @State private var hideControlsTimer: Timer?
    @State private var windowSize: CGSize = .zero
    @State private var scrollProxy: ScrollViewProxy?
    @State private var eventMonitor: Any?
    @State private var isRestoring = false
    @State private var hasSavedProgress = false
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(nsColor: .controlBackgroundColor).ignoresSafeArea()
                
                if mangaManager.currentImageURLs.isEmpty {
                    VStack {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        Text("加载中...")
                            .foregroundColor(.white)
                            .padding(.top, 10)
                    }
                } else {
                    if mangaManager.isVerticalMode {
                        verticalReadingView
                    } else {
                        horizontalReadingView
                    }
                }
                
                if showControls {
                    controlsOverlay
                }
                
                if mangaManager.showPageIndicator && !showControls {
                    pageIndicatorOverlay
                }
            }
            .onAppear {
                windowSize = geometry.size
                NSApp.activate(ignoringOtherApps: true)
                startKeyboardMonitor()
                startHideControlsTimer()
                hasSavedProgress = false
            }
            .onDisappear {
                hideControlsTimer?.invalidate()
                stopKeyboardMonitor()
                if !hasSavedProgress {
                    mangaManager.closeManga()
                    hasSavedProgress = true
                }
            }
            .onChange(of: geometry.size) { _, newSize in
                windowSize = newSize
            }
            .onTapGesture(count: 1) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showControls.toggle()
                }
                if showControls {
                    startHideControlsTimer()
                }
            }
        }
    }
    
    // MARK: - 键盘监视器
    
    private func startKeyboardMonitor() {
        stopKeyboardMonitor()
        
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let manager = MangaManager.shared
            guard manager.selectedManga != nil else { return event }
            
            var handled = false
            
            switch event.keyCode {
            case 126: // 上箭头
                if manager.isVerticalMode {
                    manager.scrollUp()
                    DispatchQueue.main.async {
                        withAnimation {
                            self.scrollProxy?.scrollTo(manager.currentPage, anchor: .top)
                        }
                    }
                    handled = true
                }
            case 125: // 下箭头
                if manager.isVerticalMode {
                    manager.scrollDown()
                    DispatchQueue.main.async {
                        withAnimation {
                            self.scrollProxy?.scrollTo(manager.currentPage, anchor: .top)
                        }
                    }
                    handled = true
                }
            case 123: // 左箭头
                if !manager.isVerticalMode {
                    manager.previousPage()
                    handled = true
                }
            case 124: // 右箭头
                if !manager.isVerticalMode {
                    manager.nextPage()
                    handled = true
                }
            default:
                break
            }
            
            return handled ? nil : event
        }
    }
    
    private func stopKeyboardMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
    
    // MARK: - 条漫视图
    
    private var verticalReadingView: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(0..<mangaManager.currentImageURLs.count, id: \.self) { index in
                        MangaImageLoader(url: mangaManager.currentImageURLs[index], maxWidth: windowSize.width * 0.95)
                            .id(index)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: ScrollOffsetKey.self,
                            value: geo.frame(in: .global).minY
                        )
                    }
                )
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .onAppear {
                scrollProxy = proxy
            }
            .onChange(of: mangaManager.currentImageURLs) { newURLs in
                if !newURLs.isEmpty {
                    let savedPage = mangaManager.currentPage
                    if savedPage >= 0 && savedPage < newURLs.count {
                        isRestoring = true
                        DispatchQueue.main.async {
                            withAnimation {
                                proxy.scrollTo(savedPage, anchor: .top)
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                isRestoring = false
                            }
                        }
                    }
                }
            }
            .onPreferenceChange(ScrollOffsetKey.self) { value in
                guard !isRestoring else { return }
                let pageSize = windowSize.height
                if pageSize > 0 {
                    let page = Int((-value / pageSize))
                    let clampedPage = max(0, min(page, mangaManager.currentImageURLs.count - 1))
                    if clampedPage != mangaManager.currentPage {
                        mangaManager.updateProgress(page: clampedPage)
                    }
                }
            }
        }
    }
    
    // MARK: - 横向翻页视图
    
    private var horizontalReadingView: some View {
        ZStack {
            if mangaManager.currentPage < mangaManager.currentImageURLs.count {
                MangaImageLoader(url: mangaManager.currentImageURLs[mangaManager.currentPage], maxWidth: windowSize.width * 0.95)
            }
        }
        .background(Color.black)
    }
    
    // MARK: - 控制层叠加视图
    
    private var controlsOverlay: some View {
        VStack {
            topControls
            Spacer()
            bottomControlsArea
        }
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.black.opacity(0.6),
                    Color.clear,
                    Color.clear,
                    Color.black.opacity(0.6)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .transition(.opacity)
    }
    
    private var topControls: some View {
        HStack {
            Button(action: {
                mangaManager.closeManga()
                hasSavedProgress = true
            }) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("书架")
                }
                .font(.body)
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.2))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            
            Spacer()
            
            Text(mangaManager.selectedManga?.title ?? "")
                .font(.headline)
                .foregroundColor(.white)
                .lineLimit(1)
            
            Spacer()
            
            Button(action: {
                NSApp.keyWindow?.toggleFullScreen(nil)
            }) {
                Image(systemName: NSApp.keyWindow?.styleMask.contains(.fullScreen) ?? false ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.body)
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.2))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
        }
        .padding()
    }
    
    private var bottomControlsArea: some View {
        VStack(spacing: 0) {
            bottomControls
            
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        if hovering {
                            showControls = true
                            hideControlsTimer?.invalidate()
                        } else {
                            startHideControlsTimer()
                        }
                    }
            }
            .frame(height: 60)
        }
    }
    
    private var bottomControls: some View {
        VStack(spacing: 10) {
            HStack {
                Text("\(mangaManager.currentPage + 1)")
                    .foregroundColor(.white)
                    .font(.caption)
                    .frame(width: 40, alignment: .trailing)
                
                Slider(
                    value: Binding(
                        get: { Double(mangaManager.currentPage) },
                        set: { newValue in
                            let page = Int(newValue)
                            mangaManager.updateProgress(page: page)
                            if mangaManager.isVerticalMode {
                                withAnimation {
                                    scrollProxy?.scrollTo(page, anchor: .top)
                                }
                            }
                        }
                    ),
                    in: 0...max(1, Double(mangaManager.currentImageURLs.count - 1)),
                    step: 1
                )
                .accentColor(.white)
                
                Text("\(mangaManager.currentImageURLs.count)")
                    .foregroundColor(.white)
                    .font(.caption)
                    .frame(width: 40, alignment: .leading)
            }
            
            HStack(spacing: 16) {
                ReadingModeMenu(mangaManager: mangaManager)
                
                Spacer()
                
                if !mangaManager.isVerticalMode {
                    HStack(spacing: 40) {
                        Button(action: {
                            mangaManager.previousPage()
                        }) {
                            Image(systemName: "chevron.left")
                                .font(.title)
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(mangaManager.currentPage == 0)
                        
                        Button(action: {
                            mangaManager.nextPage()
                        }) {
                            Image(systemName: "chevron.right")
                                .font(.title)
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(mangaManager.currentPage >= mangaManager.currentImageURLs.count - 1)
                    }
                } else {
                    HStack(spacing: 40) {
                        Button(action: {
                            mangaManager.scrollUp()
                            withAnimation {
                                scrollProxy?.scrollTo(mangaManager.currentPage, anchor: .top)
                            }
                        }) {
                            Image(systemName: "chevron.up")
                                .font(.title)
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(mangaManager.currentPage == 0)
                        
                        Button(action: {
                            mangaManager.scrollDown()
                            withAnimation {
                                scrollProxy?.scrollTo(mangaManager.currentPage, anchor: .top)
                            }
                        }) {
                            Image(systemName: "chevron.down")
                                .font(.title)
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(mangaManager.currentPage >= mangaManager.currentImageURLs.count - 1)
                    }
                }
                
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
    
    // MARK: - 页码指示器
    
    private var pageIndicatorOverlay: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Text("\(mangaManager.currentPage + 1) / \(mangaManager.currentImageURLs.count)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.7))
                    .cornerRadius(8)
                    .padding(.bottom, 20)
                Spacer()
            }
        }
        .allowsHitTesting(false)
    }
    
    // MARK: - 辅助方法
    
    private func startHideControlsTimer() {
        hideControlsTimer?.invalidate()
        hideControlsTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { _ in
            withAnimation(.easeInOut(duration: 0.3)) {
                showControls = false
            }
        }
    }
}
