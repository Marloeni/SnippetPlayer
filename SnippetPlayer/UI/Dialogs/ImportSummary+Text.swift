extension ImportSummary {

  var title: String {
    if total == 1 {
      return "The snippet couldn't be added"
    }

    if failures.count >= total {
      return "None of the \(total) snippets could be added"
    }

    return "\(failures.count) of \(total) snippets couldn't be added"
  }

  /// One line per reason, with a count only if there are several reasons.
  var message: String {
    let reasons = ImportFailure.allCases.compactMap { failure in
      let count = failures.count { $0 == failure }
      return count > 0 ? (failure, count) : nil
    }

    return reasons
      .map { failure, count in
        reasons.count > 1 ? "\(count) × \(failure.reason)" : failure.reason
      }
      .joined(separator: "\n")
  }

}

extension ImportFailure {
  fileprivate var reason: String {
    switch self {
    case .noSound: "No sound in the file."
    case .unsupportedFormat: "The format isn't supported."
    case .unavailable: "The file couldn't be loaded. Check your internet connection."
    case .notEnoughSpace: "Not enough space on this iPhone."
    case .unknown: "Something went wrong. Try again."
    }
  }
}
