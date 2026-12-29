export PATH="$HOME/.local/bin:$PATH"
# fastfetch (responsive profile and one random photo per terminal)
if (( $+commands[fastfetch] )) && [[ $- == *i* ]]; then
    _zzz_fastfetch() {
        emulate -L zsh
        setopt localoptions nocaseglob
        local ff_dir="$HOME/.local/share/fastfetch"
        local config="$ff_dir/presets/custom.jsonc"
        local -i cols=${COLUMNS:-80} rows=${LINES:-24} width reserve=65 max_photo=38 compact=0
        local -a logo_args=(--logo-type none)
        local wm_config="" niri_version="" version_info="" wm_protocol=" ({protocol-name})"
        local -a profile_args=()
        local -a photos

        [[ -r "$config" ]] || { command fastfetch; return; }
        # The PC footer is 62 cells; leave space for the original photo.
        # Use the narrow shadow wordmark only when both cannot fit.
        if (( cols < 55 || rows < 23 )); then
            [[ -r "$ff_dir/presets/compact.jsonc" ]] && config="$ff_dir/presets/compact.jsonc"
            reserve=18
            compact=1
            max_photo=18
            wm_protocol=""
        elif (( cols < 90 )); then
            [[ -r "$ff_dir/presets/medium.jsonc" ]] && config="$ff_dir/presets/medium.jsonc"
            reserve=45
        fi
        if (( cols >= reserve + 9 && rows >= 13 )) && [[ -t 1 && ( "$TERM" == xterm-kitty || -n "${KITTY_WINDOW_ID:-}" ) ]]; then
            width=$(( cols - reserve ))
            # Desktop reference uses a square photo 19 rows tall (~38 cells).
            # Shrink only to avoid wrapping in narrower terminal windows.
            (( width > max_photo )) && width=$max_photo
            if (( compact )); then
                # Preserve a square photo as large as possible next to the
                # scaled wordmark and the original three groups of stats.
                if (( cols >= 55 )); then
                    width=$(( (cols - 2) * 38 / 100 ))
                    (( width > 38 )) && width=38
                    (( width > (rows - 4) * 2 )) && width=$(( (rows - 4) * 2 ))
                fi
                (( width > cols - 18 )) && width=$(( cols - 18 ))
            fi
            if [[ ! -r "${_ZZZ_FASTFETCH_PHOTO:-}" ]]; then
                photos=("$ff_dir"/images/random/*.jpg(N.) "$ff_dir"/images/random/*.jpeg(N.) "$ff_dir"/images/random/*.png(N.))
                if (( ${#photos} )); then
                    typeset -g _ZZZ_FASTFETCH_PHOTO="${photos[$(( RANDOM % ${#photos} + 1 ))]}"
                fi
            fi
            if [[ -r "${_ZZZ_FASTFETCH_PHOTO:-}" ]]; then
                logo_args=(--logo "$_ZZZ_FASTFETCH_PHOTO" --logo-type kitty --logo-width "$width")
            fi
        fi
        # The patched executable is niri-zoom, but this is the Niri compositor.
        if [[ "${XDG_CURRENT_DESKTOP:l}" == niri || -n "${NIRI_SOCKET:-}" ]]; then
            if (( $+commands[niri] )); then
                version_info=$(command niri --version 2>/dev/null)
                niri_version="${${(z)version_info}[2]}"
                [[ "$niri_version" =~ '^[0-9][0-9A-Za-z._+-]*$' ]] || niri_version=""
            fi
            profile_args=(--niri "$niri_version")
        fi
        if (( compact )) && [[ -t 1 && ( "$TERM" == xterm-kitty || -n "${KITTY_WINDOW_ID:-}" ) ]] && (( $+commands[python3] )) && [[ -r "$ff_dir/compact-profile.py" ]]; then
            # The original six-row 3D wordmark is composited at the same
            # right-hand position as native Fastfetch; no stacked title,
            # missing letters or change to the terminal's font size.
            local -i photo_width=0
            [[ "${logo_args[1]}" == --logo ]] && photo_width=$width
            wm_config=$(mktemp "${TMPDIR:-/tmp}/zzz-fastfetch.XXXXXX.jsonc") || return
            if command python3 "$ff_dir/compact-profile.py" --base "$config" --wordmark "$ff_dir/presets/custom.jsonc" --output "$wm_config" --columns "$cols" --rows "$rows" --photo-width "$photo_width" "${profile_args[@]}"; then
                config="$wm_config"
            else
                rm -f -- "$wm_config"
                wm_config=""
            fi
        elif (( ${#profile_args} )); then
            # Fastfetch 2.72 removed per-module CLI flags. A private config
            # copy avoids mutating shared presets or printing niri-zoom.
            wm_config=$(mktemp "${TMPDIR:-/tmp}/zzz-fastfetch.XXXXXX.jsonc") || return
            if sed "/\"type\": \"wm\"/,/}/s/\"format\": .*/\"format\": \"niri${niri_version:+ $niri_version}${wm_protocol}\"/" "$config" > "$wm_config"; then
                config="$wm_config"
            fi
        fi
        {
            command fastfetch --config "$config" "${logo_args[@]}"
        } always {
            [[ -z "$wm_config" ]] || rm -f -- "$wm_config"
        }
    }

    # Keep manual Fastfetch options native rather than injecting an alias.
    fastfetch() {
        if (( $# )); then
            command fastfetch "$@"
        else
            _zzz_fastfetch
        fi
    }
    _zzz_fastfetch
fi

# p10k cache config
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi


############################################
# Download Zinit, if it's not there yet
############################################
ZINIT_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}/zinit/zinit.git"
if [[ ! -e "$ZINIT_HOME" && -z "$ZZZ_OFFLINE" ]] && command -v git >/dev/null; then
   mkdir -p "$(dirname $ZINIT_HOME)"
   git clone https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
fi
if [[ -r "$ZINIT_HOME/zinit.zsh" && -z "$ZZZ_OFFLINE" ]]; then
source "$ZINIT_HOME/zinit.zsh"


############################################
# Add in Powerlevel10k
############################################
zinit ice depth=1; zinit light romkatv/powerlevel10k


############################################
# Add in zsh plugins
############################################
zinit light zsh-users/zsh-syntax-highlighting
zinit light zsh-users/zsh-completions
zinit light zsh-users/zsh-autosuggestions
zinit light Aloxaf/fzf-tab
zinit light jeffreytse/zsh-vi-mode

# Add in snippets
zinit snippet OMZP::git
zinit snippet OMZP::sudo
# zinit snippet OMZP::tmuxinator
zinit snippet OMZP::docker
zinit snippet OMZP::command-not-found

# Disable the cursor style feature
# ZVM_CURSOR_STYLE_ENABLED=false
ZVM_INSERT_MODE_CURSOR=$ZVM_CURSOR_BLINKING_BEAM
ZVM_NORMAL_MODE_CURSOR=$ZVM_CURSOR_BLINKING_BLOCK
ZVM_OPPEND_MODE_CURSOR=$ZVM_CURSOR_BLINKING_UNDERLINE

fi
# Load completions
autoload -Uz compinit && compinit

(( $+functions[zinit] )) && zinit cdreplay -q

# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
(( $+functions[p10k] )) && source ~/.zsh/.p10k.zsh


#######################################################
# ZSH Basic Options
#######################################################
setopt autocd              # change directory just by typing its name
setopt correct             # auto correct mistakes
setopt interactivecomments # allow comments in interactive mode
setopt magicequalsubst     # enable filename expansion for arguments of the form ‘anything=expression’
setopt nonomatch           # hide error message if there is no match for the pattern
setopt notify              # report the status of background jobs immediately
setopt numericglobsort     # sort filenames numerically when it makes sense
setopt promptsubst         # enable command substitution in prompt


#######################################################
# Environment Variables
#######################################################
# export EDITOR=nvim
# export VISUAL=nvim
export EDITOR=nvim
export VISUAL=nvim
export SUDO_EDITOR=nvim
export FCEDIT=nvim
export BROWSER=firefox

if [[ -x "$(command -v bat)" ]]; then
	export MANPAGER="sh -c 'col -bx | bat -l man -p'"
	export PAGER=bat
fi

if [[ -x "$(command -v fzf)" ]]; then
	export FZF_DEFAULT_OPTS="$FZF_DEFAULT_OPTS \
	  --info=inline-right \
	  --ansi \
	  --layout=reverse \
	  --border=rounded \
	  --color=border:#27a1b9 \
	  --color=fg:#c0caf5 \
	  --color=gutter:#16161e \
	  --color=header:#ff9e64 \
	  --color=hl+:#2ac3de \
	  --color=hl:#2ac3de \
	  --color=info:#545c7e \
	  --color=marker:#ff007c \
	  --color=pointer:#ff007c \
	  --color=prompt:#2ac3de \
	  --color=query:#c0caf5:regular \
	  --color=scrollbar:#27a1b9 \
	  --color=separator:#ff9e64 \
	  --color=spinner:#ff007c \
	"
fi


#######################################################
# ZSH Keybindings
#######################################################
bindkey -v
# bindkey '^p' history-search-backward
# bindkey '^n' history-search-forward
# bindkey '^[w' kill-region
# bindkey ' ' magic-space                           # do history expansion on space
bindkey "^[[A" history-beginning-search-backward  # search history with up key
bindkey "^[[B" history-beginning-search-forward   # search history with down key
# bindkey -e # emacs mode

#######################################################
# Custom keybindings
#######################################################
bindkey '^[[1;5D' backward-word
bindkey '^[[1;5C' forward-word
bindkey -r '^V'
kill-whole-word-left() {
  zle backward-kill-word
}
zle -N kill-whole-word-left

bindkey '^[[127;6u' kill-whole-word-left

#######################################################
# History Configuration
#######################################################
HISTSIZE=10000
HISTFILE=~/.zsh/.zsh_history
SAVEHIST=$HISTSIZE
HISTDUP=erase
setopt appendhistory
setopt sharehistory
setopt hist_ignore_space
setopt hist_ignore_all_dups
setopt hist_save_no_dups
setopt hist_ignore_dups
setopt hist_find_no_dups


#######################################################
# Completion styling
#######################################################
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' menu no
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'ls --color $realpath'
zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview 'ls --color $realpath'
zstyle ':completion:*:*:docker:*' option-stacking yes
zstyle ':completion:*:*:docker-*:*' option-stacking yes


#######################################################
# ZSH Syntax highlighting
#######################################################
# source ~/.zsh/zsh-syntax-highlighting.zsh
# source ~/.zsh/catppuccin_mocha-zsh-syntax-highlighting.zsh


#######################################################
# eval functions
#######################################################
[[ -t 0 && -o zle ]] && command -v fzf >/dev/null && eval "$(fzf --zsh)" # fzf
command -v thefuck >/dev/null && eval "$(thefuck --alias)" # thefu*k
command -v thefuck >/dev/null && eval "$(thefuck --alias hell)" # thefu*k
command -v thefuck >/dev/null && eval "$(thefuck --alias damn)" # thefu*k
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"


#######################################################
# source alias and functions
#######################################################
source ~/.zsh/functions.zsh
source ~/.zsh/functions.sh
source ~/.zsh/alias.zsh
[[ ! -r ~/.zshrc.local ]] || source ~/.zshrc.local
