import SwiftUI
import MapKit

enum EditingDateField: String, Identifiable {
    case from, to
    var id: String { rawValue }
}

/// Port of newTrip.html's mobile layout (`.nt-*` rules under the
/// `max-width:640px` media query) — the desktop two-panel form+map layout
/// doesn't apply here. The map preview (Leaflet on web) is ported with
/// native MapKit instead: a world view that flies to the chosen
/// destination, matching flyToDestination()'s behavior.
struct NewTripView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = NewTripViewModel()
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 20, longitude: 10),
                           span: MKCoordinateSpan(latitudeDelta: 130, longitudeDelta: 130))
    )
    @FocusState private var destinationFocused: Bool
    @FocusState private var airlineFocused: Bool
    @State private var editingDateField: EditingDateField?
    @State private var language = LanguageManager.shared
    let onTripCreated: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                mapPreview
                VStack(alignment: .leading, spacing: 16) {
                    header
                    tripNameSection
                    destinationSection
                    travelModeSection
                    if viewModel.travelMode == .flying {
                        airlineSection
                    }
                    datesSection
                    travelersSection
                    activitiesSection
                    notesSection

                    if let message = viewModel.errorMessage {
                        Text(message).font(.montserrat(size: 13)).foregroundStyle(.red)
                    }

                    actionsSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 110)
            }
        }
        .background(Brand.bg)
        .scrollDismissesKeyboard(.interactively)
        .ignoresSafeArea(edges: .top)
    }

    // MARK: Map preview

    private var mapPreview: some View {
        Map(position: $cameraPosition) {
            if let coordinate = viewModel.destinationCoordinate {
                Marker(viewModel.destination, coordinate: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude))
                    .tint(Brand.tealA)
            }
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .frame(height: 200)
        .clipped()
        .onChange(of: viewModel.destinationCoordinate) { _, newValue in
            guard let newValue else { return }
            withAnimation(.easeInOut(duration: 1.2)) {
                cameraPosition = .region(
                    MKCoordinateRegion(
                        center: CLLocationCoordinate2D(latitude: newValue.latitude, longitude: newValue.longitude),
                        span: MKCoordinateSpan(latitudeDelta: 6, longitudeDelta: 6)
                    )
                )
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .center, spacing: 3) {
            Text(language.tr("newTrip.title")).font(.blauerNue(.heavy, size: 20)).foregroundStyle(Brand.textPrimary)
            Text(language.tr("newTrip.subtitle"))
                .font(.montserrat(size: 12)).foregroundStyle(Brand.textTertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Trip Name

    private var tripNameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label(language.tr("newTrip.tripName"), suffix: language.tr("newTrip.optional"))
            fieldRow(icon: "briefcase") {
                TextField(language.tr("newTrip.tripNamePlaceholder"), text: $viewModel.tripName)
                    .font(.montserrat(size: 14))
            }
        }
    }

    // MARK: Destination

    private var destinationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label(language.tr("newTrip.destination"))
            fieldRow(icon: "mappin.and.ellipse") {
                TextField(language.tr("newTrip.destinationPlaceholder"), text: $viewModel.destination)
                    .font(.montserrat(size: 14))
                    .focused($destinationFocused)
                    .onChange(of: viewModel.destination) { viewModel.destinationChanged() }
            }
            if destinationFocused, !viewModel.suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.suggestions.enumerated()), id: \.element.id) { index, suggestion in
                        Button {
                            viewModel.selectSuggestion(suggestion)
                            destinationFocused = false
                        } label: {
                            HStack(spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8).fill(Brand.tealA.opacity(0.1))
                                    Image(systemName: "mappin.and.ellipse").font(.system(size: 12)).foregroundStyle(Brand.tealA)
                                }
                                .frame(width: 28, height: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(suggestion.name).font(.montserrat(.medium, size: 13.5)).foregroundStyle(Brand.textPrimary)
                                    if let sub = [suggestion.admin1, suggestion.country].compactMap({ $0 }).joined(separator: ", ").nilIfEmpty {
                                        Text(sub).font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            // The row's label has no background of its own,
                            // so without this only the pin and the two lines
                            // of text are tappable — the blank right-hand
                            // side and the padding swallow the tap and the
                            // row looks like it cannot be picked at all.
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if index < viewModel.suggestions.count - 1 {
                            Rectangle().fill(Brand.border).frame(height: 1)
                        }
                    }
                }
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
            } else if let picked = viewModel.selectedDestinationLabel {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11))
                    Text(picked).font(.montserrat(.medium, size: 11.5))
                }
                .foregroundStyle(Brand.greenDark)
            }
        }
    }

    // MARK: Travel mode

    private var travelModeSection: some View {
        HStack(spacing: 10) {
            modeButton(.flying, title: language.tr("newTrip.flying"), iconName: "mode-flying")
            modeButton(.car, title: language.tr("newTrip.byCar"), iconName: "mode-car")
            modeButton(.train, title: language.tr("newTrip.byTrain"), iconName: "mode-train")
        }
    }

    private func modeButton(_ mode: TravelMode, title: String, iconName: String) -> some View {
        let isSelected = viewModel.travelMode == mode
        return Button {
            viewModel.travelMode = isSelected ? nil : mode
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(Brand.surface)
                    if let uiImage = Self.bundledImage(iconName) {
                        Image(uiImage: uiImage).resizable().scaledToFill()
                    }
                }
                .frame(width: 30, height: 30)
                .clipShape(Circle())
                .overlay(Circle().stroke(isSelected ? Brand.green : .clear, lineWidth: 2))
                Text(title).font(.montserrat(.bold, size: 11.5)).foregroundStyle(isSelected ? Brand.greenDark : Brand.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12).padding(.horizontal, 7)
            .background(isSelected ? Brand.green.opacity(0.12) : Brand.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSelected ? Brand.green : Brand.border, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: Airline

    private var airlineSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label(language.tr("newTrip.airline"))
            fieldRow(icon: "airplane") {
                TextField(language.tr("newTrip.airlineSearchPlaceholder"), text: $viewModel.airlineQuery)
                    .font(.montserrat(size: 14))
                    .focused($airlineFocused)
                    .onChange(of: viewModel.airlineQuery) {
                        if viewModel.selectedAirline?.name != viewModel.airlineQuery { viewModel.selectedAirline = nil }
                    }
            }

            if airlineFocused, !viewModel.airlineMatches.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.airlineMatches.enumerated()), id: \.element.id) { index, airline in
                        Button {
                            viewModel.selectAirline(airline)
                            airlineFocused = false
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                airlineLogo(airline, width: 40, height: 30)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(airline.name).font(.montserrat(.medium, size: 13.5)).foregroundStyle(Brand.textPrimary)
                                    // One rule per line — carry-on with its
                                    // dimensions, then checked with its fee.
                                    // Three pills on a single row wrapped
                                    // mid-value, so an airline could read
                                    // "Checked 23 kg /" above "50 lbs".
                                    VStack(alignment: .leading, spacing: 3) {
                                        ruleLine(language.tr("newTrip.carryOn"), airline.carry.dims)
                                        ruleLine(language.tr("newTrip.checked"), "\(airline.checked.weight) · \(airline.checked.fee)")
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .contentShape(Rectangle()) // same as the destination rows
                        }
                        .buttonStyle(.plain)
                        if index < viewModel.airlineMatches.count - 1 {
                            Rectangle().fill(Brand.border).frame(height: 1)
                        }
                    }
                }
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
            }

            if let selected = viewModel.selectedAirline {
                HStack(spacing: 10) {
                    airlineLogo(selected, width: 52, height: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selected.name).font(.montserrat(.bold, size: 13.5)).foregroundStyle(Brand.tealA)
                        Text(selected.rulesText).font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
                    }
                    Spacer()
                    Button { viewModel.clearAirline() } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Brand.textTertiary)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(Brand.tealA.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.tealA, lineWidth: 1.5))
            }
        }
    }

    @ViewBuilder private func airlineLogo(_ airline: AirlineInfo, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: width > 44 ? 8 : 6).fill(Color.white)
            if let url = airline.logoURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit().padding(4)
                    } else {
                        Text(airline.iata).font(.montserrat(.bold, size: 9)).foregroundStyle(Brand.tealA)
                    }
                }
            }
        }
        .frame(width: width, height: height)
        .overlay(RoundedRectangle(cornerRadius: width > 44 ? 8 : 6).stroke(Brand.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: width > 44 ? 8 : 6))
    }

    /// One baggage rule: a semibold label ("Carry-on", "Checked") followed by
    /// its value, as a single pill so the two can never be split across lines
    /// from each other.
    private func ruleLine(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.montserrat(.semibold, size: 9.5))
                .foregroundStyle(Brand.textSecondary)
            Text(value)
                .font(.montserrat(.medium, size: 9.5))
                .foregroundStyle(Brand.textTertiary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Brand.bg, in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Brand.border, lineWidth: 1))
    }

    // MARK: Dates

    private var datesSection: some View {
        HStack(spacing: 12) {
            dateField(title: language.tr("newTrip.departure"), date: $viewModel.fromDate, field: .from)
            dateField(title: language.tr("newTrip.return"), date: $viewModel.toDate, field: .to)
        }
        .onChange(of: viewModel.fromDate) { viewModel.datesChanged() }
        .onChange(of: viewModel.toDate) { viewModel.datesChanged() }
        .sheet(item: $editingDateField) { field in
            dateEditorSheet(for: field)
        }
    }

    private func dateEditorSheet(for field: EditingDateField) -> some View {
        DateRangeEditorSheet(
            initialField: field,
            fromDate: $viewModel.fromDate,
            toDate: $viewModel.toDate,
            onDone: { editingDateField = nil }
        )
    }

    private static let dateFieldFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, yyyy"
        return f
    }()

    /// A nearly-invisible DatePicker overlaid on a custom-styled field (an
    /// earlier approach here) doesn't reliably forward taps — iOS only
    /// treats the compact DatePicker's own small rendered label as its hit
    /// area, not the full frame given to it. A Button opening a sheet with
    /// a real graphical DatePicker is unambiguous instead.
    private func dateField(title: String, date: Binding<Date>, field: EditingDateField) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.montserrat(.bold, size: 9)).tracking(1.4).foregroundStyle(Brand.textTertiary)
            Button {
                editingDateField = field
            } label: {
                Text(Self.dateFieldFormatter.string(from: date.wrappedValue))
                    .font(.montserrat(size: 13))
                    .foregroundStyle(Brand.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Travelers

    private var travelersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label(language.tr("newTrip.travelers"))
            HStack(spacing: 0) {
                counterButton("−") { if viewModel.travelers > 1 { viewModel.travelers -= 1 } }
                Text("\(viewModel.travelers)")
                    .font(.montserrat(.bold, size: 15)).foregroundStyle(Brand.textPrimary)
                    .frame(minWidth: 52)
                    .padding(.vertical, 11)
                    .overlay(alignment: .leading) { Rectangle().fill(Brand.border).frame(width: 1) }
                    .overlay(alignment: .trailing) { Rectangle().fill(Brand.border).frame(width: 1) }
                counterButton("+") { if viewModel.travelers < 20 { viewModel.travelers += 1 } }
            }
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
            .fixedSize()
        }
    }

    private func counterButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol).font(.system(size: 17, weight: .light)).foregroundStyle(Brand.textSecondary)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
    }

    // MARK: Activities

    private var activitiesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label(language.tr("newTrip.tripTypeActivities"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(NewTripViewModel.activityChipCategories, id: \.self) { category in
                    activityChip(category)
                }
            }
        }
    }

    private func activityChip(_ category: PackingCategory) -> some View {
        let isSelected = viewModel.selectedActivities.contains(category)
        return Button {
            viewModel.toggleActivity(category)
        } label: {
            VStack(spacing: 5) {
                if let uiImage = Self.bundledImage(Self.activityIconName(category)) {
                    Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 26, height: 26)
                }
                Text(language.tr(Self.activityLabelKey(category)).uppercased())
                    .font(.montserrat(.bold, size: 7.5)).tracking(0.2)
                    .foregroundStyle(isSelected ? Brand.greenDark : Brand.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 74)
            .padding(.vertical, 10).padding(.horizontal, 4)
            .background(isSelected ? Brand.green.opacity(0.12) : Brand.surface, in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(isSelected ? Brand.green : Brand.border, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private static func activityIconName(_ category: PackingCategory) -> String {
        switch category {
        case .beach: "activity_beach"
        case .hiking: "activity_hiking"
        case .camping: "activity_camping"
        case .swimming: "activity_swimming"
        case .snowSports: "activity_snowsports"
        case .gym: "activity_gym"
        case .businessTrip: "activity_business"
        case .nightOut: "activity_nightout"
        case .baby: "activity_baby"
        case .themePark: "activity_themepark"
        case .festival: "activity_festival"
        case .roadTrip: "activity_roadtrip"
        case .citySightseeing: "activity_sightseeing"
        case .dining: "activity_dining"
        case .cruise: "activity_cruise"
        default: "activity_beach"
        }
    }

    /// Short display labels differing from the raw category name (matches
    /// newTrip.html's chip text, e.g. "Business Trip" chip just says
    /// "Business").
    private static func activityLabelKey(_ category: PackingCategory) -> String {
        switch category {
        case .beach: "newTrip.activity.beach"
        case .hiking: "newTrip.activity.hiking"
        case .camping: "newTrip.activity.camping"
        case .swimming: "newTrip.activity.swimming"
        case .snowSports: "newTrip.activity.snowSports"
        case .gym: "newTrip.activity.gym"
        case .businessTrip: "newTrip.activity.business"
        case .nightOut: "newTrip.activity.nightOut"
        case .baby: "newTrip.activity.baby"
        case .themePark: "newTrip.activity.themePark"
        case .festival: "newTrip.activity.festival"
        case .roadTrip: "newTrip.activity.roadTrip"
        case .citySightseeing: "newTrip.activity.sightseeing"
        case .dining: "newTrip.activity.dining"
        case .cruise: "newTrip.activity.cruise"
        default: category.translationKey
        }
    }

    // MARK: Notes

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label(language.tr("newTrip.notes"))
            TextField(language.tr("newTrip.notesPlaceholder"), text: $viewModel.notes, axis: .vertical)
                .font(.montserrat(size: 13.5))
                .lineLimit(4...6)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
        }
    }

    // MARK: Actions

    private var actionsSection: some View {
        Button {
            Task {
                if await viewModel.save() {
                    onTripCreated()
                    dismiss()
                }
            }
        } label: {
            HStack(spacing: 7) {
                if viewModel.isSaving {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                    Text(language.tr("newTrip.createTrip")).font(.montserrat(.bold, size: 13))
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(isDisabled ? Brand.border : Brand.green, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .padding(.top, 10)
        .overlay(alignment: .top) { Rectangle().fill(Brand.border).frame(height: 1) }
    }

    private var isDisabled: Bool {
        viewModel.isSaving || viewModel.destination.trimmingCharacters(in: .whitespaces).isEmpty
    }

    // MARK: Shared field chrome

    private func label(_ text: String, suffix: String? = nil) -> some View {
        HStack(spacing: 5) {
            Text(text.uppercased()).font(.montserrat(.bold, size: 9.5)).tracking(1.6).foregroundStyle(Brand.textTertiary)
            if let suffix {
                Text(suffix).font(.montserrat(size: 9.5)).foregroundStyle(Brand.textTertiary)
            }
        }
    }

    @ViewBuilder
    private func fieldRow<Content: View>(icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14)).foregroundStyle(Brand.textTertiary).frame(width: 16)
            content()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1.5))
    }

    private static var imageCache: [String: UIImage] = [:]

    private static func bundledImage(_ name: String) -> UIImage? {
        if let cached = imageCache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        imageCache[name] = image
        return image
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

#Preview {
    NavigationStack { NewTripView(onTripCreated: {}) }
}

/// Picking a departure date used to leave you looking at a "Done" button,
/// with the return date a second trip through the same sheet. The mobile
/// web flow hands you the return picker the moment departure is chosen,
/// so this does too: one sheet, two steps, no dismiss in between.
///
/// It is a separate view rather than inline state on NewTripView because
/// the step has to RESET each time the sheet opens. Held on the parent it
/// would persist, and opening "Return" after a previous run would reopen
/// on departure.
private struct DateRangeEditorSheet: View {
    let initialField: EditingDateField
    @Binding var fromDate: Date
    @Binding var toDate: Date
    let onDone: () -> Void

    @State private var step: EditingDateField
    @State private var language = LanguageManager.shared

    init(initialField: EditingDateField, fromDate: Binding<Date>, toDate: Binding<Date>, onDone: @escaping () -> Void) {
        self.initialField = initialField
        self._fromDate = fromDate
        self._toDate = toDate
        self.onDone = onDone
        self._step = State(initialValue: initialField)
    }

    var body: some View {
        NavigationStack {
            Group {
                if step == .from {
                    DatePicker("", selection: $fromDate, displayedComponents: .date)
                } else {
                    /* The return can't precede departure. Enforcing it in the
                       picker is kinder than validating after the fact — the
                       invalid days simply aren't tappable. */
                    DatePicker("", selection: $toDate, in: fromDate..., displayedComponents: .date)
                }
            }
            .datePickerStyle(.graphical)
            .labelsHidden()
            .padding()
            .navigationTitle(step == .from ? language.tr("newTrip.departure") : language.tr("newTrip.return"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(step == .from && initialField == .from
                           ? language.tr("common.next")
                           : language.tr("common.done")) {
                        if step == .from && initialField == .from { advanceToReturn() } else { onDone() }
                    }
                }
            }
            /* Tapping a day is the signal to move on. Only when the sheet was
               opened on departure — someone who tapped "Return" directly wants
               that field and nothing else. */
            .onChange(of: fromDate) {
                guard step == .from, initialField == .from else { return }
                advanceToReturn()
            }
        }
        .presentationDetents([.medium])
    }

    /// Carries the existing trip length forward rather than snapping to a
    /// fixed gap: moving a 10-day trip a week later should still be 10 days.
    /// Falls back to a week when the old range is no longer valid.
    private func advanceToReturn() {
        if toDate <= fromDate {
            let gap = max(1, Calendar.current.dateComponents([.day], from: fromDate, to: toDate).day ?? 0)
            toDate = Calendar.current.date(byAdding: .day, value: gap > 0 ? gap : 7, to: fromDate) ?? fromDate
        }
        withAnimation(.easeInOut(duration: 0.18)) { step = .to }
    }
}
