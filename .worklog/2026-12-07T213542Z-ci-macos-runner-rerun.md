**Their words:**

> the github CI reported that some tests failed. please check.

> Try again

**What I did:**

I read the GitHub Actions runs on lostwoods91/never-say-it-twice. Two runs ("Same-call pairing…" and "Firm pairing note…") show as failed. In both, Ubuntu and Windows passed. The macOS job ran no tests: GitHub never gave it a runner ("The job was not acquired by Runner of type hosted even after multiple attempts"), and it timed out after 15 minutes. So no test failed.
When they said "Try again", I re-ran the failed macOS job of both runs with `gh run rerun --failed`. I also ran `tests/run.sh` locally: 376 passed, 0 failed. I don't know yet how the re-runs ended.

**Files changed:** none (this log entry only)

**Where it stands:** Waiting on GitHub. Both macOS re-runs are queued. If macOS runners are still short, they may time out the same way again. That would not be a code problem.
