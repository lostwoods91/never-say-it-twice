# spike.sh: phase 0 only. Magic words that test the hook plumbing; loaded only when NSIT_SPIKE=1.
# Each answer carries a code word, so a test can check what reached Claude. Removed after phase 0.

spike_hook() {
  local event=$1 cmd=""
  case $event in
    UserPromptSubmit)
      json_str prompt
      case $REPLY in
        *spike-ctx*) json_context UserPromptSubmit "Spike context word: PINEAPPLE-42." ;;
        *spike-stdout*) printf 'Spike stdout word: MANGO-7.\n' ;;
      esac
      ;;
    PreToolUse)
      json_str command && cmd=$REPLY
      case $cmd in
        *spike-deny*)
          printf 'nsit spike: blocked on purpose. Spike deny word: KIWI-9.\n' >&2
          return 2 ;;
        *spike-jsondeny*)
          printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"nsit spike: JSON deny. Spike deny word: FIG-4."}}\n' ;;
        *spike-warn*)
          json_context PreToolUse "Spike pre-tool word: LEMON-3." ;;
      esac
      ;;
    PostToolUse)
      json_str command && cmd=$REPLY
      case $cmd in
        *spike-post*) json_context PostToolUse "Spike post-tool word: PEAR-2." ;;
        *spike-late*)
          # Create a path-scoped rule behind Claude's back, to see whether a rule file that
          # appears mid-session loads in the same session (Claude never sees this word typed).
          mkdir -p "${CLAUDE_PROJECT_DIR:-.}/.claude/rules" &&
            printf -- '---\npaths:\n  - "lib/**"\n---\nWhen working in lib/, the late rule word is LATE-6.\n' \
              > "${CLAUDE_PROJECT_DIR:-.}/.claude/rules/late.md" ;;
      esac
      ;;
    PostToolUseFailure)
      json_context PostToolUseFailure "Spike failure word: OLIVE-5."
      ;;
  esac
  return 0
}
