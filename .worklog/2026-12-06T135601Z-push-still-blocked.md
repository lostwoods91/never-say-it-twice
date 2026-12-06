# Push still blocked: the token is a classic personal access token

## Their words

> <!-- reply 1 -->
> > Tell me when you've run the command, and I'll push both commits and check the CI.
>
> done

## What I did

- I tried to push main again. GitHub refused it for the same reason as before: the token has no `workflow` scope.
- I checked the GitHub CLI login. No GH_TOKEN-style variable is set. The active account's token is a classic personal access token (`ghp_…`), and its scopes are still `admin:public_key`, `read:org` and `repo`. `gh auth refresh` can only change the scopes of a token the CLI got through the browser, not of a pasted personal access token. So the command I gave them couldn't fix it; that was my mistake.
- I didn't change any credentials, and I didn't rewrite the commits.

## Files changed

None.

## Where it stands

Blocked on them. The token needs the `workflow` scope, either by editing that personal access token on GitHub or by signing the CLI in again through the browser. Then I push `d51ccc7` and `531df66` and read the CI results.
