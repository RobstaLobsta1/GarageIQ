import Foundation

func expectError(_ block: () throws -> Void, containing text: String) {
    do { try block(); preconditionFailure("Expected an error") }
    catch { precondition(GarageIQAPIError.message(for: error).contains(text)) }
}

let production = try APIConfig.validateBaseURL("https://example.com/api")
precondition(production.appendingPathComponent("session").absoluteString == "https://example.com/api/session")
expectError({ _ = try APIConfig.validateBaseURL("http://example.com") }, containing: "address")
expectError({ _ = try APIConfig.validateBaseURL("https://user:pass@example.com") }, containing: "address")
expectError({ _ = try APIConfig.validateBaseURL("https://example.com/?token=secret") }, containing: "address")
let url = URL(string: "https://example.com")!
func response(_ code: Int) -> HTTPURLResponse { HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil)! }
try GarageIQAPIError.status(response(200))
expectError({ try GarageIQAPIError.status(response(401)) }, containing: "session expired")
expectError({ try GarageIQAPIError.status(response(429)) }, containing: "too many requests")
expectError({ try GarageIQAPIError.status(response(503)) }, containing: "temporarily unavailable")
precondition(GarageIQAPIError.message(for: URLError(.timedOut)).contains("too long"))
precondition(GarageIQAPIError.message(for: URLError(.notConnectedToInternet)).contains("internet connection"))
let valid = #"{"assessment":"Review recommended","explanation":"Review records","recommendedSoon":["Oil"],"considerations":[],"observations":[],"missingInformation":[],"drivingAssumptions":[],"weeklyMilesLow":null,"weeklyMilesHigh":null}"#.data(using: .utf8)!
let analysis = try JSONDecoder().decode(VehicleAnalysis.self, from: valid)
precondition(analysis.recommendedSoon == ["Oil"])
expectError({ _ = try JSONDecoder().decode(VehicleAnalysis.self, from: Data("{}".utf8)) }, containing: "unexpected response")
print("Backend configuration, response decoding, and error handling checks passed")
