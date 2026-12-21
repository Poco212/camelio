# History
HISTFILE=~/.histfile
HISTSIZE=5000
SAVEHIST=5000
setopt appendhistory sharehistory incappendhistory

# Completion
autoload -Uz compinit
compinit
zstyle ':completion:*' menu select

# Prompt sederhana & bersih
PROMPT='%F{cyan}%n@%m%f %F{blue}%~%f %# '