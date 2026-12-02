import Models
import Testing

extension BaseSuite {
  @Suite
  struct PostTests {
    /// `@ObservableState` notifies the view only when the new value isn't equal to
    /// the old one, and `TestStore` compares state with the same `==`. An `==` that
    /// skips a field (e.g. compares only `id`) hides that field's changes from both.
    @Test
    func equalityIncludesAllFields() {
      let original = Post.fixture(1)
      let mutations: [(inout Post) -> Void] = [
        { $0.id = 2 },
        { $0.body = "Changed" },
        { $0.reactions.dislikes = 1 },
        { $0.reactions.likes = 1 },
        { $0.tags = ["changed"] },
        { $0.title = "Changed" },
        { $0.userID = 2 },
        { $0.views = 1 },
      ]
      for mutate in mutations {
        var changed = original
        mutate(&changed)
        #expect(changed != original)
      }
    }
  }
}
