# Testing Policy

After every implementation change, before committing, **explicitly evaluate** whether tests are needed and state your reasoning to the user. Don't skip this step silently.

1. **Evaluate:** Does this change add testable logic branches, modify existing behavior, or fix a bug? If yes, add tests. If the change is purely wiring/view-layer with no testable logic, say so and skip.

2. **For new logic:** Extract pure functions / guards / helpers where possible. Write unit tests for every branch.

3. **For bug fixes:** Write a regression test that would have caught the bug. The test should fail without the fix and pass with it.

4. **Test levels:**
   - **Unit tests:** Pure logic, model properties, service methods with mocked dependencies.
   - **Integration tests:** Cross-service flows.
   - **Data integrity tests:** Shared data (e.g., databases, config files) — structure, reference consistency, completeness.

5. **After adding tests:** Run the full test suite and report the count. Never commit with failing tests.

6. **No real API tokens in tests.** Mock all network calls. Tests must be free and fast.
