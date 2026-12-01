# Red-green-commit

Read at phase 2 (implement) of `/simplifions-ship`, and again for the review's fixes. The test-writing reference is `/simplifions-tdd`.

- **First action of this phase**: copy the plan's step list verbatim into your todo list, one todo per step — paraphrasing the plan is how steps get silently dropped
- A step that only removes dead code (`remove <what>` in the plan) skips 1–4: remove, run the related tests, then 5–8.
- A step that changes structure with behaviour unchanged (`refactor <what>` in the plan) skips 1–4: refactor with the existing tests green before and after, then 5–8.
- A step the plan gives a test (§ [When a step gets a test](#when-a-step-gets-a-test)) follows the **red-green-commit** cycle; any other step skips 1–4: change the code, run the related tests, then 5–8:
  1. **Red**: Write the failing test(s) specified in the plan step. When an outside rule drives the change (a publication date, a threshold), one example per real case the rule produces, the why in its name. A test proves what the change does, never that code the diff removed is gone: the diff shows that. JavaScript has no test tool here: its red is a feature-map drive that fails before the change (`REVIEW.md` § 7). A fix that stops a wrong effect tests that effect, in the case that motivated it. No spy (`have_received`) on a call whose result another assertion already checks
  2. Run the test (`docker compose exec web bundle exec rspec <file>`) — confirm it fails for the expected reason (not a typo/syntax error)
  3. **Green**: Implement the minimum code needed to make the test pass
  4. Run the test — confirm it passes
  5. **Refactor = less indirection, not fewer lines** (the step's own code; the review covers the whole change): each test and each method reads top to bottom without jumping around. A table of lambdas, `instance_exec`, a helper returning tuples to destructure, or an inline `begin…end` memo is not a refactor: if this step wrote one, rewrite it. Never introduce an abstraction the plan doesn't name (a `shared_examples` or a `build_x` memo reader is readability, not an abstraction); if one feels necessary mid-step, stop and flag it instead of improvising. Re-run tests to confirm still green
  6. Lint: `docker compose exec web bin/rubocop -a`; the full suite runs once, before the push
  7. **Commit**: tests and implementation ship in the same commit, with the message written by `/simplifions-commit`: the plan step is context the log reader does not have
  8. Update the session's Plan step
- **Spike exception**: If the plan was flagged as a spike during `/simplifions-challenge`, the red-green cycle is optional — but note skipped tests in the plan file so review catches them.
- **A change the plan names but the step could do without gets its own commit**, before the commit that uses it: a boy-scout cleanup, a new hook in a base class, a rename. Folded into a feature commit, it reads as a required change.
- **Design tripwire**: when a plan step's design does not hold (the approved construct breaks a test or hides a failure), stop: the report carries a comment asking Thomas, with what broke, for the user to post on the issue ([`simplifions-work` § Linear](../simplifions-work/SKILL.md#linear)), and the session is `blocked`. Never swap in another construct, least of all one the plan's `Design:` line rejected: the shape is the planner's call.
- **Scope tripwire**: the diff stops at the issue's scope, never at a line count. A change the plan did not name goes in the session file and to the user; a diff that outgrows a commit-by-commit read is guided as `simplifions-commit/pull-request.md` says, never split into a PR that ships half a functionality.
- If tests fail unrelated to the plan, note them and continue
- No blocking on flaky feature tests
- **Learning capture**: a non-trivial problem met and solved during implementation (unexpected behaviour, framework gotcha, debugging dead-end) becomes a proposed change to `CLAUDE.md` or to a `simplifions-*` skill, under the plan's « For the reviewer » so it reaches the PR body: Thomas decides whether it lands. Never the agent's local memory: the next contributor's session would not see it.

## When a step gets a test

A test the agent writes from its own reading of the intent repeats the code it checks. A step starts with a failing test only when that test carries **intent from outside the code**:
- a reproduced bug, from its report, before the fix (a review finding or a comment of Thomas's included);
- a user flow the issue or the user describes, through the page that serves it (`spec/requests/`);
- a public contract others use: a published URL (a redirect of an old URL included), the sitemap;
- cases the user gave in the issue, the plan or the conversation;
- a **risky case**: a bug there would open the admin to a visitor, show a brouillon publicly, lose or overwrite data (the Grist import, the data.gouv refresh, a deletion, « Abandonner le brouillon »), break a call out of the site (to Grist, to data.gouv, the Matomo tracking), or go unnoticed (the nightly refresh of the catalogue, a date, a limit, « Publier le brouillon »).

How each test is written: [`simplifions-tdd`](../simplifions-tdd/SKILL.md).

Every other step is proven by the feature-map drive of phase 3, a removal the user sees included.

The risky cases a change meets go under the plan's « For the reviewer », and so reach Thomas in the PR body: those covered, and those left untested, each with its why. So does an existing test that breaks with no behaviour change intended, with whether the test or the code is wrong: it is never adapted to pass. A test that only repeats the implementation is proposed there for deletion, never repaired.
