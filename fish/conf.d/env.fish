zoxide init fish | source
set -gx DIRENV_LOG_FORMAT ""
direnv hook fish | source

set -gx EDITOR nvim

# opencode
fish_add_path /Users/michalurban/.opencode/bin

# .NET / Android dev
set -gx JAVA_HOME (/usr/libexec/java_home -v 17)
set -gx ANDROID_HOME /opt/homebrew/share/android-commandlinetools
fish_add_path $ANDROID_HOME/cmdline-tools/latest/bin
fish_add_path $ANDROID_HOME/platform-tools
fish_add_path $ANDROID_HOME/emulator
source "$HOME/.cargo/env.fish"
