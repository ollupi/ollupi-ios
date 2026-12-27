import SwiftUI

struct ReplyText: View {
    let text: String
    var workspaceID: String? = nil
    var environmentID: String? = nil

    @ScaledMetric(relativeTo: .subheadline) private var bodySize: CGFloat = 15
    @ScaledMetric(relativeTo: .subheadline) private var codeSize: CGFloat = 13
    @ScaledMetric(relativeTo: .headline) private var h2Size: CGFloat = 17
    @ScaledMetric(relativeTo: .subheadline) private var h3Size: CGFloat = 15.5
    @ScaledMetric(relativeTo: .footnote) private var quoteSize: CGFloat = 14
    @ScaledMetric(relativeTo: .footnote) private var tableSize: CGFloat = 13

    private func rich(_ source: String, size: CGFloat, baseWeight: Font.Weight = .regular) -> AttributedString {
        var result = (try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(source)

        for run in result.runs {
            let range = run.range
            if let intent = run.inlinePresentationIntent {
                if intent.contains(.code) {
                    result[range].font = .system(size: min(codeSize, size - 1.2), design: .monospaced)
                    result[range].backgroundColor = Color.duskSurface
                    result[range].foregroundColor = Color.duskInk
                } else if intent.contains(.stronglyEmphasized) {
                    result[range].font = .system(size: size, weight: .semibold)
                } else if intent.contains(.emphasized) {
                    result[range].font = .system(size: size, weight: baseWeight).italic()
                }
            }
        }
        return result
    }

    private func spacing(before index: Int, in blocks: [ReplyMarkdown.Block]) -> CGFloat {
        guard index > 0 else { return 0 }
        let prev = blocks[index - 1]
        let curr = blocks[index]
        switch (prev, curr) {
        case (_, .heading(let level, _)):
            return level <= 2 ? 16 : 12
        case (.heading, _):
            return 5
        case (.unorderedItem, .unorderedItem), (.orderedItem, .orderedItem):
            return 5.5
        case (.rule, _), (_, .rule):
            return 10
        default:
            return 10
        }
    }

    var body: some View {
        let blocks = ReplyMarkdown.parse(text)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks.indices, id: \.self) { index in
                let topGap = spacing(before: index, in: blocks)
                blockView(blocks[index])
                    .padding(.top, topGap)
            }
        }
        .foregroundStyle(Color.duskText)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: ReplyMarkdown.Block) -> some View {
        switch block {
        case .heading(let level, let title):
            Text(rich(title, size: level <= 2 ? h2Size : h3Size, baseWeight: .semibold))
                .font(.system(size: level <= 2 ? h2Size : h3Size, weight: .semibold))
                .tracking(level <= 2 ? -0.2 : -0.1)
                .lineSpacing(2.5)
                .foregroundStyle(Color.duskText)
        case .paragraph(let content):
            Text(rich(content, size: bodySize))
                .font(.system(size: bodySize))
                .lineSpacing(4.2)
                .foregroundStyle(Color.duskText)
        case .media(let alt, let source):
            WorkspaceMediaView(alt: alt, source: source, workspaceID: workspaceID, environmentID: environmentID)
                .id([workspaceID, environmentID, source])
        case .unorderedItem(let content):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("•")
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(Color.duskInk.opacity(0.62))
                    .frame(width: 11, alignment: .center)
                Text(rich(content, size: bodySize))
                    .font(.system(size: bodySize))
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .orderedItem(let number, let content):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(number).")
                    .font(.system(size: bodySize - 1, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.duskMuted)
                    .frame(minWidth: 18, alignment: .trailing)
                Text(rich(content, size: bodySize))
                    .font(.system(size: bodySize))
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .quote(let content):
            Text(rich(content, size: quoteSize))
                .font(.system(size: quoteSize))
                .lineSpacing(3.8)
                .foregroundStyle(Color.duskMuted)
                .padding(.vertical, 2)
                .padding(.leading, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Color.duskInk.opacity(0.32))
                        .frame(width: 2.5)
                }
                .padding(.vertical, 2)
        case .rule:
            Rectangle()
                .fill(Color.duskLine)
                .frame(height: 1)
                .padding(.vertical, 2)
        case .table(let headers, let rows):
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 0) {
                    GridRow {
                        ForEach(headers.indices, id: \.self) { col in
                            Text(rich(headers[col], size: tableSize, baseWeight: .semibold))
                                .font(.system(size: tableSize, weight: .semibold))
                                .foregroundStyle(Color.duskText)
                                .padding(.vertical, 8)
                        }
                    }
                    ForEach(rows.indices, id: \.self) { r in
                        GridRow {
                            ForEach(headers.indices, id: \.self) { col in
                                let value = col < rows[r].count ? rows[r][col] : ""
                                Text(rich(value, size: tableSize))
                                    .font(.system(size: tableSize))
                                    .foregroundStyle(Color.duskMuted)
                                    .padding(.vertical, 7)
                            }
                        }
                        .overlay(alignment: .top) {
                            Rectangle().fill(Color.duskLine).frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 2)
            }
            .background(Color.duskSurface.opacity(0.65), in: shape)
            .overlay(shape.strokeBorder(Color.duskLine, lineWidth: 1))
        }
    }
}
