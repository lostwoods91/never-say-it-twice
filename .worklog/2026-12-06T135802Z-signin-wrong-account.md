# The new sign-in went to a different GitHub account; push held

## Their words

> Sign in again

## What I did

- I read the Terminal tab where they ran `gh auth login -h github.com -s workflow -w`. The login worked, but for a different GitHub account of theirs [removed], not the account that owns this repo.
- With `gh auth status` I checked that this other account is now the CLI's active account, and the only one with the `workflow` scope. The repo owner's account still has its old token, without `workflow`.
- I did not push. A push now would go out under the other account. I didn't change any login or active account either.

## Files changed

None.

## Where it stands

Blocked on them. They need to sign in again as the repo owner's account: in the browser, the device page must be signed in as that account. That also makes it the active account again. Then I push `d51ccc7` and `531df66` and read the CI results.
