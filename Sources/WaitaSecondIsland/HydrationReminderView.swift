import SwiftUI

struct HydrationReminderView: View {
    var body: some View {
        Label {
            Text("Time to drink some water")
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        } icon: {
            Image(systemName: "drop.fill")
                .foregroundStyle(Color(red: 0.47, green: 0.85, blue: 0.96))
                .accessibilityHidden(true)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.96), in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.14)) }
        .accessibilityElement(children: .combine)
    }
}
