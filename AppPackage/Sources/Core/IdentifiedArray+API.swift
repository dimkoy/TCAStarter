import ComposableArchitecture
import Foundation

extension IdentifiedArray {
  /// Safe construction from network data: the backend may return a duplicate (one
  /// element on the boundary of two pages), and `init(uniqueElements:)` crashes on
  /// duplicates. The newer element wins.
  public init(fromAPI elements: some Sequence<Element>) where Element: Identifiable, ID == Element.ID {
    self.init(elements, id: \.id, uniquingIDsWith: { _, new in new })
  }

  /// Appends the next page without duplicates: existing elements are updated in
  /// place, new ones are appended.
  public mutating func appendPage(_ elements: some Sequence<Element>) where Element: Identifiable, ID == Element.ID {
    for element in elements {
      self[id: element.id] = element
    }
  }
}
