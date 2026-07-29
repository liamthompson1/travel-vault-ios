import Orion

@MainActor
func resolvePageInfo(path: String, pageType: String?) -> (OrionEventPageType, OrionEventPageSystem) {
    if let pt = pageType {
        // Native new-trip wizard stages: `stage{n}-{input}` on the native-wizard
        // system (the page type carries the stage/input directly).
        if pt.hasPrefix("stage") {
            return (OrionEventPageType(rawValue: pt), .nativeWizard)
        }
        switch pt {
        case "home":                       return (.home, .heha)
        case "your_trips":                 return (.yourTrips, .heha)
        case "trip_details":               return (.tripDetails, .heha)
        case "trip_planner":               return (.tripPlanner, .heha)
        case "support":                    return (.support, .landing)
        case "account":                    return (.account, .account)
        case "account_login":              return (.accountLogin, .account)
        case "view_bookings":              return (.viewBookings, .manageBooking)
        case "booking_details":            return (.bookingDetails, .manageBooking)
        case "booking_actions":            return (.bookingActions, .manageBooking)
        case "heha_results":               return (.hehaResults, .heha)
        case "information_feedback_form":  return (.informationFeedbackForm, .information)
        default: break
        }
    }
    let clean = path.hasPrefix("/") ? String(path.dropFirst()) : path
    if clean.isEmpty || clean == "home" { return (.home, .heha) }
    if clean == "trips-app" || clean.hasPrefix("trips/") || clean.hasPrefix("trips-app/") {
        let parts = clean.split(separator: "/")
        return parts.count >= 3 ? (.tripDetails, .heha) : (.yourTrips, .heha)
    }
    // Native trip editors (trip/travellers-edit, trip/final-destination-edit)
    // are trip-scoped screens, not the home page.
    if clean.hasPrefix("trip/") { return (.tripDetails, .heha) }
    if clean.hasPrefix("customer/bookings") { return (.viewBookings, .manageBooking) }
    if clean.hasPrefix("support") { return (.support, .landing) }
    if clean.hasPrefix("customer/account") { return (.account, .account) }
    return (.home, .heha)
}
