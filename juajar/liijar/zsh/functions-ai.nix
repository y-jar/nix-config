# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: `jai` shell entry to the Go binary (TUI with no args, subcommands pass through).
# -=-=-=-=-=-=-=-=-=-=-=
# The binary lives in the user profile (packaged from ./jai). This function only
# makes bare `jai` open the live TUI instead of printing usage.
{ ... }:
''
  jai() {
    if [ "$#" -eq 0 ]; then
      command jai tui
    else
      command jai "$@"
    fi
  }
''
