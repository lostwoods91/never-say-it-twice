**Their words:**

bash: :ONLY=s4 s4b: command not found

**What I did:**

- They had run my PowerShell form of the rerun command in a bash terminal: bash read `$env` as an empty variable, which left `:ONLY=s4 s4b` as a command. I gave them the bash form of both commands instead.

**Files changed:** none (only this entry).

**Where it stands:** waiting for them to run the two commands in their terminal and send the report paths.
