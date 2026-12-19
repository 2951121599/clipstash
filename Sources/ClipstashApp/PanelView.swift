import AppKit
import SwiftUI

// MARK: - 缩略图缓存

/// 行悬浮态（避免使用 @State 宏）
final class HoverModel: ObservableObject {
    static let shared = HoverModel()
    @Published var id: UUID?
}

final class ThumbCache {
    static let shared = ThumbCache()
    private let cache = NSCache<NSString, NSImage>()

    func image(for item: ClipItem) -> NSImage? {
        guard let name = item.imageFile else { return nil }
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard let url = item.imageURL, let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }
}

// MARK: - 面板

struct PanelView: View {
    @ObservedObject var vm: PanelViewModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5)
            filterBar
            if vm.store.settings.monitoringPaused {
                pausedBar
            }
            content
            footer
        }
        .frame(width: Theme.panelWidth)
        .frame(maxHeight: .infinity)
        .background(
            ZStack {
                VisualEffect(material: .popover)
                Color(nsColor: .windowBackgroundColor).opacity(0.62)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
        )
    }

    // MARK: 头部

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)

            ClipSearchField(
                text: $vm.query,
                onSubmit: { shift in vm.activateSelected(copyOnly: shift) },
                onMove: { delta in vm.moveSelection(delta) },
                onCancel: {
                    if vm.query.isEmpty {
                        vm.panelController?.hide()
                    } else {
                        vm.query = ""
                    }
                }
            )
            .frame(height: 24)

            if !vm.query.isEmpty {
                Button {
                    vm.query = ""
                    FocusBus.shared.field?.window?.makeFirstResponder(FocusBus.shared.field)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }

            Text(vm.query.isEmpty ? "\(vm.totalCount) 条" : "\(vm.items.count) 条结果")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 18)
        .frame(height: 54)
    }

    // MARK: 筛选

    private var allActive: Bool {
        vm.kindFilter == nil && !vm.favoritesOnly && vm.categoryFilter == nil
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip(title: "全部", active: allActive) {
                    vm.resetFilters()
                }
                chip(title: "收藏", icon: "star.fill", active: vm.favoritesOnly) {
                    vm.favoritesOnly.toggle()
                    vm.kindFilter = nil
                    vm.categoryFilter = nil
                    vm.refresh()
                }
                ForEach(vm.availableKinds, id: \.self) { kind in
                    chip(title: kind.displayName,
                         icon: kind.symbolName,
                         active: vm.kindFilter == kind && !vm.favoritesOnly && vm.categoryFilter == nil) {
                        vm.favoritesOnly = false
                        vm.categoryFilter = nil
                        vm.kindFilter = (vm.kindFilter == kind) ? nil : kind
                        vm.refresh()
                    }
                }
                if !vm.categories.isEmpty {
                    Rectangle()
                        .fill(Color.primary.opacity(0.12))
                        .frame(width: 1, height: 14)
                        .padding(.horizontal, 3)
                    ForEach(vm.categories, id: \.self) { category in
                        chip(title: category, icon: "tag", active: vm.categoryFilter == category) {
                            vm.favoritesOnly = false
                            vm.kindFilter = nil
                            vm.categoryFilter = (vm.categoryFilter == category) ? nil : category
                            vm.refresh()
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .frame(height: 42)
    }

    private func chip(title: String, icon: String? = nil, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(active ? Color.white : Color.secondary)
            .background(
                Capsule().fill(active ? Theme.accent : Color.primary.opacity(0.07))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var pausedBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "pause.circle.fill").font(.system(size: 11))
            Text("记录已暂停，菜单栏图标里可以恢复")
                .font(.system(size: 11))
            Spacer()
        }
        .foregroundStyle(Theme.accent)
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
        .background(Theme.accent.opacity(0.08))
    }

    // MARK: 列表

    @ViewBuilder
    private var content: some View {
        if vm.items.isEmpty {
            emptyState
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(vm.items.enumerated()), id: \.element.id) { index, item in
                            ClipRow(item: item, selected: index == vm.selection, index: index, vm: vm)
                                .id(item.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                .onChange(of: vm.selection) { _, newValue in
                    guard newValue >= 0, newValue < vm.items.count else { return }
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(vm.items[newValue].id, anchor: .center)
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 9) {
            Image(systemName: vm.query.isEmpty ? "tray" : "magnifyingglass")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.tertiary)
            Text(vm.query.isEmpty ? "还没有剪贴记录" : "没找到匹配的内容")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            Text(vm.query.isEmpty ? "在任何 App 里按 ⌘C，内容会自动出现在这里" : "换个关键词，或者清掉筛选条件试试")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 底部

    private var footer: some View {
        HStack(spacing: 13) {
            hint("↵", "粘贴")
            hint("⇧↵", "只复制")
            hint("⌘⌫", "删除")
            hint("⌘D", "收藏")
            hint("⌥1-9", "快选")
            Spacer()
            Text("⌥Space 呼出 / 关闭")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .frame(height: 34)
        .background(Color.primary.opacity(0.035))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 0.5)
        }
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 4)
                .padding(.vertical, 1.5)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.08)))
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 单行

struct ClipRow: View {
    let item: ClipItem
    let selected: Bool
    let index: Int
    @ObservedObject var vm: PanelViewModel
    @ObservedObject private var hover = HoverModel.shared

    private var hovering: Bool { hover.id == item.id }

    var body: some View {
        HStack(spacing: 11) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.displayTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    if item.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(Theme.accent)
                    }
                    if item.copyCount > 1 {
                        Text("×\(item.copyCount)")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.tertiary)
                    }
                }
                Text(item.displaySubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            meta
        }
        .padding(.horizontal, 10)
        .frame(height: 68)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? Color.primary.opacity(0.09)
                      : (hovering ? Color.primary.opacity(0.045) : Color.clear))
        )
        .overlay(alignment: .leading) {
            if selected {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent)
                    .frame(width: 4, height: 30)
                    .offset(x: 1)
            }
        }
        .contentShape(Rectangle())
        .onHover { inside in
            if inside {
                hover.id = item.id
            } else if hover.id == item.id {
                hover.id = nil
            }
        }
        .onTapGesture(count: 2) {
            vm.select(index: index)
            vm.paste(item: item)
        }
        .onTapGesture {
            vm.select(index: index)
            vm.copy(item: item)
        }
        .contextMenu { contextMenu }
    }

    @ViewBuilder
    private var leading: some View {
        switch item.kind {
        case .image:
            if let image = ThumbCache.shared.image(for: item) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding(3)
                }
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                )
            } else {
                iconTile
            }
        case .color:
            if let hex = item.colorHex, let color = NSColor.fromHex(hex) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: color))
                    .frame(width: 42, height: 42)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                    )
            } else {
                iconTile
            }
        default:
            iconTile
        }
    }

    private var iconTile: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(Theme.tint(for: item.kind).opacity(0.16))
            .frame(width: 42, height: 42)
            .overlay(
                Image(systemName: item.kind.symbolName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.tint(for: item.kind))
            )
    }

    private var meta: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Text(TimeFormat.relative(item.createdAt))
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            HStack(spacing: 5) {
                if let category = item.category, !category.isEmpty {
                    Text(category)
                        .font(.system(size: 9.5, weight: .medium))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Theme.accent.opacity(0.16)))
                        .foregroundStyle(Theme.accent)
                }
                if let app = item.sourceApp, !app.isEmpty {
                    Text(app)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
        .frame(width: 118, alignment: .trailing)
    }

    @ViewBuilder
    private var contextMenu: some View {
        Button(item.isFavorite ? "取消收藏" : "收藏") {
            vm.store.toggleFavorite(id: item.id)
        }
        Menu("归类到") {
            Button("无分类") { vm.setCategory(nil, for: item) }
            ForEach(vm.categories, id: \.self) { category in
                Button(category) { vm.setCategory(category, for: item) }
            }
        }
        Divider()
        Button("复制") { vm.copy(item: item) }
        Button("粘贴") { vm.paste(item: item) }
        Divider()
        Button("删除", role: .destructive) { vm.store.delete(id: item.id) }
    }
}
