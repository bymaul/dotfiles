# .zshenv - environment for every zsh instance (interactive or not).

: "${XDG_CACHE_HOME:=$HOME/.cache}"
: "${XDG_STATE_HOME:=$HOME/.local/state}"

export PATH="$HOME/.npm-global/bin:$HOME/.local/bin:$PATH"

export EDITOR="nvim"
export VISUAL="nvim"

# --- Local env extensions ---
() {
    local dir="${XDG_CONFIG_HOME:-$HOME/.config}/zsh.d"
    local frag
    [[ -d "$dir" ]] || return 0
    setopt localoptions nullglob
    for frag in "$dir"/*.zshenv; do
        source "$frag"
    done
}
