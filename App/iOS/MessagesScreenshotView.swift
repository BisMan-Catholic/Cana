import CanaKit
import Messages
import SwiftUI

/// Screenshot mode only: the real iMessage app views (the same SwiftUI views the
/// extension shows) inside a Messages-style conversation, for App Store iMessage
/// screenshots.
struct MessagesScreenshotView: View {
    /// messages-compact, messages-expanded (choosing a cycle) or messages-chart (charting today).
    let scene: String
    private var expanded: Bool { scene != "messages-compact" }
    @Environment(ChartSession.self) private var session
    @State private var model = MessagesModel()

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                transcript.padding(.horizontal, 12).padding(.vertical, 8)
            }
            .defaultScrollAnchor(.bottom)
            inputBar
            MessagesRootView(model: model)
                .frame(height: expanded ? 520 : 270)
                .background(Color(.secondarySystemBackground))
        }
        .background(Color(.systemBackground))
        .onAppear {
            session.reload()
            model.style = expanded ? .expanded : .compact
            if scene == "messages-chart" { model.chartingDate = session.today }
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Circle()
                .fill(LinearGradient(colors: [.gray.opacity(0.6), .gray], startPoint: .top, endPoint: .bottom))
                .frame(width: 52, height: 52)
                .overlay(Text("A").font(.title2.weight(.semibold)).foregroundStyle(.white))
            HStack(spacing: 2) {
                Text("Anne").font(.caption.weight(.medium))
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder
    private var transcript: some View {
        VStack(spacing: 10) {
            textBubble("Could you send me this cycle before our follow-up on Thursday?", outgoing: false)
            if !expanded, let cycle = model.cycles.first {
                textBubble("Here it is!", outgoing: true)
                let doc = model.printable(cycle)
                appBubble(doc)
                pdfBubble(doc)
                HStack { Spacer(); Text("Delivered").font(.caption2).foregroundStyle(.secondary) }
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.title3)
                .frame(width: 34, height: 34)
                .background(Color(.systemGray5), in: Circle())
            Capsule()
                .stroke(Color(.systemGray4))
                .frame(height: 36)
                .overlay(alignment: .leading) {
                    Text("iMessage").foregroundStyle(.secondary).padding(.leading, 14)
                }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func textBubble(_ text: String, outgoing: Bool) -> some View {
        HStack {
            if outgoing { Spacer(minLength: 60) }
            Text(text)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(outgoing ? Color.blue : Color(.systemGray5), in: RoundedRectangle(cornerRadius: 18))
                .foregroundStyle(outgoing ? .white : .primary)
            if !outgoing { Spacer(minLength: 60) }
        }
    }

    private func appBubble(_ doc: PrintableCycle) -> some View {
        HStack {
            Spacer()
            VStack(alignment: .leading, spacing: 0) {
                ChartBubbleCard(doc: doc)
                VStack(alignment: .leading, spacing: 2) {
                    Text(doc.title).font(.subheadline.weight(.semibold))
                    Text("\(doc.method.shortName) · \(doc.rangeText)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(width: ChartBubbleCard.width, alignment: .leading)
                .background(Color(.systemGray5))
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
        }
    }

    private func pdfBubble(_ doc: PrintableCycle) -> some View {
        HStack {
            Spacer()
            HStack(spacing: 10) {
                Image(systemName: "doc.richtext.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.coral)
                VStack(alignment: .leading, spacing: 2) {
                    Text(doc.fileName).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text("PDF Document").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(width: ChartBubbleCard.width, alignment: .leading)
            .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 18))
        }
    }
}
