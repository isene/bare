; bare - interactive shell in x86_64 Linux assembly
; No libc. Pure syscalls. Bare metal.
;
; Build: nasm -f elf64 bare.asm -o bare.o && ld bare.o -o bare

BITS 64
DEFAULT REL

; ── Syscall numbers ──────────────────────────────────────────────────
%define SYS_READ      0
%define SYS_WRITE     1
%define SYS_OPEN      2
%define SYS_CLOSE     3
%define SYS_STAT      4
%define SYS_FSTAT     5
%define SYS_ACCESS    21
%define X_OK          1
%define SYS_LSEEK     8
%define SYS_MMAP      9
%define SYS_MPROTECT  10
%define SYS_MUNMAP    11
%define SYS_BRK       12
%define SYS_IOCTL     16
%define SYS_FCNTL     72
%define SYS_POLL      7
%define POLLIN        1
%define SYS_PIPE      22
%define SYS_DUP2      33
%define SYS_RENAME    82
%define SYS_WRITEV    20
%define SYS_LINK      86
%define SYS_UNLINK    87
%define SYS_FORK      57
%define SYS_EXECVE    59
%define SYS_EXIT      60
%define SYS_WAIT4     61
%define SYS_KILL      62
%define SYS_GETCWD    79
%define SYS_CHDIR     80
%define SYS_GETDENTS64 217
%define SYS_GETPID    39
%define SYS_GETUID    102
%define SYS_GETGID    104
%define SYS_SETPGID   109
%define SYS_GETPGID   121
%define SYS_GETPPID   110
%define SYS_TCSETPGRP 0  ; via ioctl
%define SYS_RT_SIGACTION 13
%define SYS_RT_SIGPROCMASK 14

; ioctl constants
%define TCGETS     0x5401
%define TCSETS     0x5402
%define TCSETSW    0x5403
%define TIOCSPGRP  0x5410
%define TIOCGPGRP  0x5411

; termios flags
%define ICANON  0x2
%define ECHO    0x8
%define ISIG    0x1
%define ECHOCTL 0x200
%define VMIN   6
%define VTIME  5

; open flags
%define O_RDONLY  0
%define O_WRONLY  1
%define O_RDWR    2
%define O_CREAT   0x40
%define O_TRUNC   0x200
%define O_APPEND  0x400
%define O_DIRECTORY 0x10000

; signal constants
%define SIGINT  2
%define SIGQUIT 3
%define SIGWINCH 28
%define SA_RESTORER 0x04000000
%define SYS_RT_SIGRETURN 15
%define SIGCONT 18
%define SIGTSTP 20
%define SIGTTIN 21
%define SIGTTOU 22
%define SIGCHLD 17
%define SIGHUP  1
%define SIGTERM 15
%define SIG_IGN 1
%define SIG_DFL 0

; wait flags
%define WUNTRACED 2
%define WNOHANG   1

; dirent64 structure offsets
%define DIRENT64_D_INO     0
%define DIRENT64_D_OFF     8
%define DIRENT64_D_RECLEN  16
%define DIRENT64_D_TYPE    18
%define DIRENT64_D_NAME    19

; Max constants
%define MAX_ENV_ENTRIES 256
%define MAX_ENV_STORAGE 65536
%define MAX_GLOB_RESULTS 4096
%define MAX_GLOB_BUF 262144
%define GLOB_QUEUE_MAX 262144
%define MAX_TAB_RESULTS 1024
%define TAB_BUF_SIZE (MAX_TAB_RESULTS * 300) ; names are cut at 255
%define MAX_NICKS 64
%define MAX_NICK_STORAGE 8192
%define MAX_GNICKS 64
%define MAX_GNICK_STORAGE 4096
%define MAX_ABBREVS 64
%define MAX_ABBREV_STORAGE 4096
%define MAX_BOOKMARKS 64
%define MAX_BM_STORAGE 8192
%define MAX_DIR_HISTORY 64
; Hard cap on persistent shell history entries. With dedup on (smart or
; full mode), 1024 distinct commands is more than any normal user
; accumulates in months. Older entries roll off when the cap is hit so
; suggestion / Ctrl-R lookups stay O(N) at a small N.
%define MAX_HIST 1024
%define MAX_ARGS        4000        ; words in one command
%define MAX_CHAIN       1024        ; commands in one ; && || line
%define MAX_REDIR       8           ; redirections in one command
%define RK_WRITE        1           ; redirection kinds
%define RK_APPEND       2
%define RK_READ         3
%define RK_DUP          4
%define RK_HERE         5
%define EXPAND_MAX      16380       ; expanded line, fits line_buf
%define SUBST_CAP       16383       ; bytes of $(...) output kept
%define F_DUPFD_CLOEXEC 1030
%define HIST_BUF_SIZE   524288      ; in-memory history text (hist_buf)
%define HIST_LOAD_MAX   262144      ; newest bytes of the file read at startup
%define HIST_CBUF_SIZE  1048576     ; newest bytes read when compacting the file
%define HIST_CLINES_MAX 8192        ; lines kept while compacting
%define MAX_PIPE_SEGMENTS 16
%define MAX_JOBS 32
%define JOB_CMD_MAX 128             ; bytes kept of a job's command

; Color setting indices
%define C_USER     0
%define C_HOST     1
%define C_CWD      2
%define C_PROMPT   3
%define C_CMD      4
%define C_NICK     5
%define C_GNICK    6
%define C_PATH     7
%define C_SWITCH   8
%define C_BOOKMARK 9
%define C_COLON    10
%define C_GIT      11
%define C_STAMP    12
%define C_TABSEL   13
%define C_TABOPT   14
%define C_SUGGEST  15
%define C_USER_ROOT 16
%define C_HOST_ROOT 17
%define NUM_COLORS 18

; Config flag bits
%define CFG_AUTO_CORRECT      0
%define CFG_COMPLETION_FUZZY  1
%define CFG_RPROMPT           2
%define CFG_AUTO_PAIR         3
%define CFG_SHOW_TIPS         4
%define CFG_SHOW_CMD          5
%define CFG_HIST_DEDUP_FULL   6
%define CFG_HIST_DEDUP_SMART  7
%define CFG_SHOW_GIT_BRANCH   8
%define CFG_GIT_STATUS_FORK   9

; Syscalls for timing and terminal size
%define SYS_CLOCK_GETTIME 228
%define CLOCK_MONOTONIC   1

; TIOCGWINSZ ioctl
%define TIOCGWINSZ 0x5413

; ── Data section ─────────────────────────────────────────────────────
section .data

prompt_str:     db 27, '[1m', 27, '[38;5;39m'  ; bold + blue
prompt_user:    db 'bare', 27, '[0m'            ; reset
prompt_sep:     db 27, '[38;5;245m', '> ', 27, '[0m'  ; gray >
prompt_len      equ $ - prompt_str

newline:        db 10
space_char:     db ' '
err_fork:       db "bare: fork failed", 10
err_fork_len    equ $ - err_fork
err_exec:       db "bare: command not found: "
err_exec_len    equ $ - err_exec
err_usage_bare:
    db "Usage: bare [-l|--login] [-c command] [--bench] [--help]", 10
    db "Interactive shell in x86_64 Linux assembly. No libc, pure syscalls.", 10
err_usage_bare_len equ $ - err_usage_bare
err_cd:         db "bare: cd: no such directory", 10
err_cd_len      equ $ - err_cd
err_pipe:       db "bare: pipe failed", 10
err_pipe_len    equ $ - err_pipe
err_export:     db "bare: export: invalid format", 10
err_export_len  equ $ - err_export

; Builtin command strings
str_cd:         db "cd", 0
str_exit:       db "exit", 0
str_pwd:        db "pwd", 0
str_export:     db "export", 0
str_unset:      db "unset", 0
str_history:    db "history", 0

; Colon command strings
str_nick:       db ":nick", 0
str_gnick:      db ":gnick", 0
str_abbrev:     db ":abbrev", 0
str_bm:         db ":bm", 0
str_dirs:       db ":dirs", 0
str_rmhistory:  db ":rmhistory", 0
str_rehash:     db ":rehash", 0
str_reload:     db ":reload", 0
str_theme:      db ":theme", 0
str_calc:       db ":calc", 0
str_stats:      db ":stats", 0
str_jobs:       db ":jobs", 0
str_fg:         db ":fg", 0
str_bg:         db ":bg", 0
str_env:        db ":env", 0
str_config:     db ":config", 0
str_validate:   db ":validate", 0
str_save_sess:  db ":save_session", 0
str_load_sess:  db ":load_session", 0
str_list_sess:  db ":list_sessions", 0
str_del_sess:   db ":delete_session", 0
str_record:     db ":record", 0
str_replay:     db ":replay", 0
str_save:       db ":save", 0
str_backup:     db ":backup", 0
str_restore:    db ":restore", 0
str_version:    db ":version", 0
str_info:       db ":info", 0
str_help:       db ":help", 0
str_time:       db "time", 0
str_pushd:      db "pushd", 0
str_popd:       db "popd", 0
str_exec:       db "exec", 0
script_err_msg: db "bare: cannot open script", 10
script_err_msg_len equ $ - script_err_msg
exec_usage_msg: db "exec: usage: exec COMMAND [ARG...]", 10
exec_usage_len  equ $ - exec_usage_msg
exec_notfound_pre: db "exec: "
exec_notfound_pre_len equ $ - exec_notfound_pre
exec_notfound_suf: db ": not found", 10
exec_notfound_suf_len equ $ - exec_notfound_suf

; Colon command dispatch table: pairs of (string_ptr, handler_ptr), sentinel (0,0)
colon_dispatch_table:
    dq str_nick, handle_nick
    dq str_gnick, handle_gnick
    dq str_abbrev, handle_abbrev
    dq str_bm, handle_bm
    dq str_dirs, handle_dirs
    dq str_rmhistory, handle_rmhistory
    dq str_rehash, handle_rehash
    dq str_reload, handle_reload
    dq str_version, handle_version
    dq str_help, handle_help
    dq str_jobs, handle_jobs
    dq str_fg, handle_fg
    dq str_bg, handle_bg
    dq str_theme, handle_theme
    dq str_env, handle_env
    dq str_config, handle_config
    dq str_calc, handle_calc
    dq str_stats, handle_stats
    dq str_validate, handle_validate
    dq str_info, handle_info
    dq str_save, handle_save
    dq str_backup, handle_backup
    dq str_restore, handle_restore
    dq str_save_sess, handle_save_session
    dq str_load_sess, handle_load_session
    dq str_list_sess, handle_list_sessions
    dq 0, 0

; Version string
version_str:    db "bare 0.2.63", 10, 0
version_str_len equ $ - version_str - 1

; Config file suffix
config_suffix:  db "/.barerc", 0

; State file suffix
state_suffix:   db "/.barestate", 0

; PATH executable cache file (persists exe_cache between sessions so we
; can skip the ~600ms PATH directory scan on every shell startup).
exec_cache_suffix: db "/.bare_exe_cache", 0

; Error messages for new features
err_nick:       db "bare: nick: usage: :nick name = value", 10
err_nick_len    equ $ - err_nick
err_bm:         db "bare: bm: usage: :bm [name] [path] [#tags]", 10
err_bm_len      equ $ - err_bm

; Prompt components
prompt_at:      db "@", 0
prompt_colon:   db ": ", 0
prompt_arrow:   db "> ", 0
prompt_git_open: db " (", 0
prompt_git_close: db ")", 0
prompt_tilde:   db "~", 0
git_head_prefix: db "ref: refs/heads/", 0
git_head_file:  db "/.git/HEAD", 0
dot_git_dir:    db ".git", 0
etc_hostname:   db "/etc/hostname", 0

; Nick display
nick_arrow:     db " = ", 0

; Clear screen sequence
clear_screen_seq: db 27, "[2J", 27, "[H"
clear_screen_len equ $ - clear_screen_seq

; Clear to end of line (used for suggestion cleanup)
clr_eol_global: db 27, "[K"
clr_eol_len equ $ - clr_eol_global

; Color themes: each is NUM_COLORS bytes in order of C_* constants
; Indices: user, host, cwd, prompt, cmd, nick, gnick, path, switch, bookmark, colon, git, stamp, tabsel, tabopt, suggest
theme_names:
    dq .tn_default, .tn_solarized, .tn_dracula, .tn_gruvbox, .tn_nord, .tn_monokai
    dq 0
.tn_default:   db "default", 0
.tn_solarized: db "solarized", 0
.tn_dracula:   db "dracula", 0
.tn_gruvbox:   db "gruvbox", 0
.tn_nord:      db "nord", 0
.tn_monokai:   db "monokai", 0

theme_data:
; default:    user host cwd  prompt cmd nick gnick path switch bm  colon git stamp tabsel tabopt suggest
; Indices: user host cwd prompt cmd nick gnick path switch bm colon git stamp tabsel tabopt suggest user_root host_root
.td_default:   db 2,  2,  81, 208, 48,  6,  33,   3,   6,    5,  4,   208, 245,  7,   245,  240, 196, 196
.td_solarized: db 64, 64, 37, 136, 33,  37, 33,   136, 37,   125,33,  166, 245,  7,   245,  240, 196, 196
.td_dracula:   db 84, 84, 141,212, 84,  117,189,  228, 117,  212,189, 215, 245,  7,   245,  240, 196, 196
.td_gruvbox:   db 142,142,214,208, 142, 108,109,  223, 108,  175,109, 208, 245,  7,   245,  240, 196, 196
.td_nord:      db 110,110,111,173, 110, 110,111,  222, 110,  139,111, 173, 245,  7,   245,  240, 196, 196
.td_monokai:   db 148,148,81, 208, 148, 81, 141,  228, 81,   197,141, 208, 245,  7,   245,  240, 196, 196

; :info text
info_text:
    db 27, "[38;5;48m"
    db "  _                       ", 10
    db " | |__   __ _ _ __ ___    ", 10
    db " | '_ \ / _` | '__/ _ \   ", 10
    db " | |_) | (_| | | |  __/   ", 10
    db " |_.__/ \__,_|_|  \___|   ", 10
    db 27, "[0m", 10
    db "  Interactive shell in x86_64 Linux assembly", 10
    db "  No libc, no runtime, pure syscalls. Part of CHasm.", 10, 10
    db "  Features: dynamic prompt with git dirty indicator, multi-pipe, command substitution,", 10
    db "  brace/history/glob expansion (including **), nick/gnick/abbrev aliases, bookmarks,", 10
    db "  inline NAME? help (type s? / show? / gs? to see what a name resolves to),", 10
    db "  interactive tab cycling with LS_COLORS, switch completion from --help, Ctrl-R search,", 10
    db "  inline suggestions, job control, 6 color themes, syntax highlighting, here-strings,", 10
    db "  auto-pair brackets, multi-line editing, calculator, backslash-space file escaping,", 10
    db "  SIGWINCH resize handling, UTF-8 cursor movement, config persistence, and more.", 10, 10
    db "  Config: ~/.barerc    History: ~/.bare_history    Plugins: ~/.bare/plugins/", 10
    db "  Companion: bareconf (TUI configurator)    Website: https://isene.org", 10, 10
info_text_len equ $ - info_text

; Startup tips
tip_count equ 9
tip_table:
    dq .tip0, .tip1, .tip2, .tip3, .tip4, .tip5, .tip6, .tip7, .tip8
.tip0: db "Tip: Use :nick to create command aliases", 10, 0
.tip1: db "Tip: Ctrl-R searches history interactively", 10, 0
.tip2: db "Tip: Type a directory name to auto-cd into it", 10, 0
.tip3: db "Tip: :bm name saves a bookmark, type its name to jump", 10, 0
.tip4: db "Tip: :theme dracula/gruvbox/nord/solarized/monokai", 10, 0
.tip5: db "Tip: $(cmd) for command substitution, {a,b,c} for braces", 10, 0
.tip6: db "Tip: :abbrev gs = git status (expands on space)", 10, 0
.tip7: db "Tip: Ctrl-Z suspends, :jobs lists, :fg resumes", 10, 0
.tip8: db "Tip: Type NAME? (e.g. s? show?) to see what a name resolves to", 10, 0

; Plugin path suffix
plugin_suffix:  db "/.bare/plugins/", 0

; Default PATH for searching executables
default_path:   db "/usr/local/bin:/usr/bin:/bin", 0

; Shell name for display
shell_name:     db "bare", 0

; History file path suffix
hist_suffix:    db "/.bare_history", 0
hist_tmp_suffix: db ".tmp.", 0
exp_home_name:  db "HOME", 0
cwd_changed_old: db "OLDPWD=", 0
cwd_changed_new: db "PWD=", 0
bare_prefix_msg: db "bare: "
err_cannot_open: db ": cannot open", 10
err_cannot_open_len equ $ - err_cannot_open
err_redir_target: db "bare: a redirection has no file name", 10
err_redir_target_len equ $ - err_redir_target
err_too_many_args: db "bare: too many arguments (4000 at most)", 10
err_too_many_args_len equ $ - err_too_many_args
builtin_names:  dq str_cd, str_exit, str_pwd, str_export, str_unset
                dq str_history, str_pushd, str_popd, str_exec, 0
hex_digits:     db "0123456789abcdef"

; Background job message
bg_open:        db "[", 0
bg_close:       db "]", 10, 0
bg_jobsep:      db "] ", 0

; Dot and dotdot for filtering directory entries
dot_name:       db ".", 0
dotdot_name:    db "..", 0

; Default LS_COLORS used when the env var is unset (e.g. bare spawned
; by a window manager outside any login-shell context). Matches the
; spirit of GNU dircolors -b output trimmed to the most-used keys.
default_ls_colors:
 db "di=38;5;111;1:ln=38;5;248;1:ex=38;5;46:bd=38;5;196;4:cd=38;5;198;4:"
 db "pi=38;5;124;4:so=38;5;196;4:do=38;5;197;4:fi=0:no=0:or=38;5;212;3:"
 db "ow=38;5;197;4;100:tw=38;5;255;3;100:st=38;5;255;3:sg=38;5;255;4;100:"
 db "su=38;5;255;4;100;1:mh=38;5;248;3:ca=38;5;197;4:"
 db "*.tar=38;5;130:*.tgz=38;5;130:*.gz=38;5;130:*.bz2=38;5;130:"
 db "*.xz=38;5;130:*.zip=38;5;130:*.7z=38;5;130:*.deb=38;5;130:"
 db "*.rpm=38;5;130:*.jar=38;5;130:"
 db "*.jpg=38;5;141:*.jpeg=38;5;141:*.png=38;5;141:*.gif=38;5;141:"
 db "*.bmp=38;5;141:*.svg=38;5;141:*.webp=38;5;141:*.ico=38;5;141:"
 db "*.mp3=38;5;81:*.flac=38;5;81:*.wav=38;5;81:*.ogg=38;5;81:"
 db "*.mp4=38;5;81:*.mkv=38;5;81:*.webm=38;5;81:*.mov=38;5;81:"
 db "*.pdf=38;5;160:*.epub=38;5;160:*.mobi=38;5;160:"
 db "*.md=38;5;229:*.txt=38;5;229:*.org=38;5;229:"
 db "*.c=38;5;148:*.cpp=38;5;148:*.h=38;5;148:*.hpp=38;5;148:"
 db "*.rs=38;5;148:*.go=38;5;148:*.py=38;5;148:*.rb=38;5;148:"
 db "*.js=38;5;148:*.ts=38;5;148:*.sh=38;5;148:*.asm=38;5;148:"
 db 0
default_ls_colors_end:

section .bss

; TTY flag (1 if stdin is a terminal, 0 if pipe)
is_tty:         resq 1

; Input buffer
input_buf:      resb 4096
input_len:      resq 1

; Line editing buffer (16KB to handle large exports like LS_COLORS)
line_buf:       resb 16384
line_len:       resq 1
cursor_pos:     resq 1

; Partial-redraw state. prev_line_buf is a snapshot of line_buf taken
; after each successful full or partial render. On the next keystroke,
; full_redraw compares line_buf against the snapshot to find the first
; differing byte and skips re-outputting the unchanged prefix (incl.
; the prompt) — fixes the per-keystroke flicker noticed on low-
; bandwidth connections. Issue isene/bare#5.
;
; needs_full_redraw forces the slow path on the next render. Set by:
;   - read_line entry (terminal state unknown)
;   - history navigation Up/Down (whole buffer changes)
;   - Ctrl-L screen clear
;   - tab completion (after drawing candidates)
;   - SIGWINCH (terminal resized — wrap positions may have shifted)
prev_line_buf:  resb 16384
prev_line_len:  resq 1
needs_full_redraw: resq 1
pr_first_diff:  resq 1
pr_first_diff_col: resq 1
pr_byte_off:    resq 1
pr_output_len:  resq 1

; Argument parsing
argv_ptrs:      resq MAX_ARGS + 1
argv_lit:       resb MAX_ARGS + 1 ; 1 = word had a quoted or escaped part
argv_buf:       resb 40960      ; the words, quotes removed
redir_count:    resq 1          ; redirections of this command, in order
redir_fd:       resd MAX_REDIR
redir_kind:     resb MAX_REDIR  ; RK_*
redir_arg:      resq MAX_REDIR  ; target text, or the source fd for RK_DUP
saved_std_fds:  resd 3          ; fds 0-2 while a builtin is redirected
exp_word_start: resq 1          ; expand_line: start of the current word
esc_mode:       resb 1          ; put_escaped: 0 plain, 1 in "...", 2 one word
ecs_in_dq:      resb 1          ; expand_cmd_subst: inside "..."
cd_dash_print:  resb 1          ; cd - prints the directory it went to
stdin_seekable: resb 1          ; 0 unknown, 1 a file, 2 a pipe
tab_reinject:   resb 1          ; key that closed the tab list, to process
tab_list_cells: resq 1          ; cells the tab list printed
tab_page_first: resq 1          ; first name of the page the tab list shows
tab_page_end:   resq 1          ;   and the one behind its last
input_fd:       resd 1          ; where commands come from: 0, or the script

; Leading-env prefix support: `VAR=val [VAR2=val2 ...] cmd args`.
; Detected after parse_argv; applied in the child between fork and
; execve so the parent's env stays clean (matches bash semantics).
env_prefix_ptrs: resq 16
env_prefix_count: resq 1
argc:           resq 1

; Working directory
cwd_buf:        resb 4096
lcd_buf:        resb 8192          ; chdir_logical: cwd + "/" + target, cleaned
lcd_ok:         resb 1             ; 1 = lcd_buf is the new cwd (cwd_changed)

; Path search buffer
path_buf:       resb 4096
exec_path:      resb 4096

; Environment pointer (saved from stack at entry)
envp:           resq 1

; Original termios (for raw mode toggle)
orig_termios:   resb 60
raw_termios:    resb 60

; History
hist_buf:       resb HIST_BUF_SIZE ; 512KB history buffer
hist_lines:     resq 8192       ; pointers to history lines
hist_count:     resq 1
hist_dirty:     resq 1          ; 1 if an entry rolled off via cap rotation
                                ; this session — next save needs to be a
                                ; rewrite, not an append, to compact the
                                ; on-disk file.
hist_persisted: resq 1          ; entries already written to disk; save
                                ; appends only newer ones so concurrent
                                ; bare instances don't overwrite each
                                ; other's history
hist_pos:       resq 1          ; current position when browsing
hist_path:      resb 256        ; full path to history file
hist_tmp_path:  resb 272        ; <hist_path>.tmp, for the compaction rename
hist_stat:      resb 144        ; struct stat for the history file size
hist_cbuf:      resb HIST_CBUF_SIZE ; compaction: the file as read (BSS, untouched until used)
hist_obuf:      resb HIST_CBUF_SIZE ; compaction: the file as written
hist_clines:    resq HIST_CLINES_MAX

; Pipe file descriptors
pipe_fds:       resd 2

; Temp buffers
tmp_buf:        resb 4096
num_buf:        resb 32

; Redirect filenames
redir_out:      resq 1          ; pointer to output redirect filename
redir_in:       resq 1          ; pointer to input redirect filename
redir_herestring: resq 1       ; pointer to here-string content (<<<)
redir_append:   resq 1          ; 1 if >>, 0 if >

; Signal handling
child_pid:      resq 1

; ── New BSS for added features ───────────────────────────────────────

; Last exit status for $? and && / ||
last_status:    resq 1

; Expand buffer (tilde + env var expansion)
expand_buf:     resb 16384

; LS_COLORS cache. Cached once at startup (find in envp, copy raw value
; here, null-terminate). Lookups are linear scans over this buffer
; — LS_COLORS typically has 500–700 entries (~10 KB) which is fine
; for cold-tab-completion frequency.
lscolors_buf:   resb 16384
lscolors_len:   resq 1                 ; bytes copied (0 = unset)
lscolors_inited: resq 1

; dir_color path-pattern table. Loaded from ~/.barerc lines like
;   dir_color = MakeItSimple 172
; The syntax highlighter substring-matches each path-shaped token
; against these patterns; matches paint with `\033[38;5;Nm`.
%define DIR_COLOR_MAX 64
%define DIR_COLOR_POOL_SZ 4096
dir_color_count: resq 1
dir_color_pat_ptrs: resq DIR_COLOR_MAX  ; pointers into dir_color_pool
dir_color_pat_lens: resq DIR_COLOR_MAX  ; cached strlen for each pattern
dir_color_codes: resb DIR_COLOR_MAX     ; 256-color code (1..255)
dir_color_pool:  resb DIR_COLOR_POOL_SZ
dir_color_pool_pos: resq 1

; Restore-sequence stash for emit_path_token. Set by caller, read after
; each match. Lets the prompt's CWD render keep its outer color across
; pattern matches without emit_path_token having to know about prompt
; state.
emit_path_restore_ptr: resq 1
emit_path_restore_len: resq 1

; Pre-built "\033[38;5;<c_cwd>m" used by the prompt CWD render as the
; restore sequence handed to emit_path_token.
cwd_restore_buf: resb 16
cwd_restore_len: resq 1

; Custom environment array and storage (for export/unset)
env_array:      resq MAX_ENV_ENTRIES    ; pointers to "VAR=VALUE" strings
env_count:      resq 1                  ; number of entries
env_storage:    resb MAX_ENV_STORAGE    ; storage for new entries
env_pack_buf:   resb MAX_ENV_STORAGE    ; env_storage_pack scratch
pwd_env_buf:    resb 4200               ; "PWD=..." / "OLDPWD=..."
env_storage_pos: resq 1                ; next free byte in env_storage
env_inited:     resq 1                 ; 1 if env_array has been initialized

; Glob expansion
glob_results:   resq MAX_GLOB_RESULTS  ; pointers to matched filenames
glob_count:     resq 1
glob_buf:       resb MAX_GLOB_BUF      ; storage for matched filenames
glob_buf_pos:   resq 1
glob_dir_buf:   resb 4096              ; buffer for getdents64
glob_path_buf:  resb 4096              ; temp for building paths
glob_queue:     resb GLOB_QUEUE_MAX    ; BFS queue for ** glob (null-separated dir paths)
glob_cur_dir:   resb 4096              ; the ** folder being scanned
glob_dot_implied: resb 1               ; ** had no folder in front: print no ./
glob_queue_wpos: resq 1               ; write position in queue
glob_queue_rpos: resq 1               ; read position in queue

; Expanded argv (after glob expansion)
expanded_argv:  resq MAX_GLOB_RESULTS + 8 ; expanded argv array
expanded_argc:  resq 1

; Tab completion
tab_results:    resq MAX_TAB_RESULTS   ; matching completions
tab_types:      resb MAX_TAB_RESULTS   ; file type for each match (d_type)
tab_count:      resq 1
tab_buf:        resb TAB_BUF_SIZE      ; storage for tab matches
tab_buf_pos:    resq 1
tab_word_buf:   resb 256               ; current word being completed
csi_params:     resb 32                ; collected CSI parameter bytes
csi_param_len:  resq 1                 ; live count (rcx is clobbered by syscall)
tab_saved_dtype: resb 1               ; d_type from last file match
tab_dir_buf:    resb 4096              ; directory listing buffer

; Chain parsing
chain_cmds:     resq MAX_CHAIN         ; pointers to individual commands
chain_ops:      resb MAX_CHAIN         ; operator: 0=none, 1=;, 2=&&, 3=||
chain_count:    resq 1
chain_abort:    resb 1                 ; a command died of Ctrl-C: stop the line

; PID cache
my_pid:         resq 1

; ── Config system BSS ───────────────────────────────────────────────

; Config file buffer
config_buf:     resb 16384

; Nick aliases (command aliases)
nick_names:     resq MAX_NICKS          ; pointers to name strings
nick_values:    resq MAX_NICKS          ; pointers to expansion strings
nick_count:     resq 1
nick_storage:   resb MAX_NICK_STORAGE
nick_storage_pos: resq 1               ; next free byte in storage

; Global nick aliases
gnick_names:    resq MAX_GNICKS
gnick_values:   resq MAX_GNICKS
gnick_count:    resq 1
gnick_storage:  resb MAX_GNICK_STORAGE
gnick_storage_pos: resq 1

; Abbreviations
abbrev_names:   resq MAX_ABBREVS
abbrev_values:  resq MAX_ABBREVS
abbrev_count:   resq 1
abbrev_storage: resb MAX_ABBREV_STORAGE
abbrev_storage_pos: resq 1

; Bookmarks
bm_names:       resq MAX_BOOKMARKS      ; name strings
bm_paths:       resq MAX_BOOKMARKS      ; path strings
bm_tags:        resq MAX_BOOKMARKS      ; tag strings (space-separated)
bm_count:       resq 1
bm_storage:     resb MAX_BM_STORAGE
bm_storage_pos: resq 1                  ; next free byte in bm_storage. Was
                                        ; derived by walking the last entry's
                                        ; strings, which only holds while every
                                        ; write appends; redefining a bookmark
                                        ; writes in the middle of the list.

; Color settings (256-color codes, one byte each)
color_settings: resb NUM_COLORS

; Config flags (bitfield)
config_flags:   resq 1

; Completion limit
completion_limit: resq 1

; Slow command threshold (seconds, 0 = disabled)
slow_cmd_threshold: resq 1

; Directory history
dir_history:    resq MAX_DIR_HISTORY    ; pointers to path strings
dir_hist_count: resq 1
dir_hist_storage: resb 8192
dir_hist_pos:   resq 1                 ; next free byte in storage

; Directory stack (pushd/popd)
dir_stack:      resq 32
dir_stack_count: resq 1
dir_stack_storage: resb 4096

; Multi-pipe support
pipe_segments:  resq MAX_PIPE_SEGMENTS  ; pointers to pipe segments
pipe_seg_count: resq 1
pipe_fds_array: resd 32                 ; 16 pipes x 2 fds
pipe_child_pids: resq MAX_PIPE_SEGMENTS

; Job control
job_pids:       resq MAX_JOBS
job_pgids:      resq MAX_JOBS
job_status:     resq MAX_JOBS           ; 0=running, 1=stopped, 2=done
job_cmds:       resq MAX_JOBS           ; pointers to command strings
job_count:      resq 1
job_cmd_storage: resb MAX_JOBS * JOB_CMD_MAX
pipe_pgid:      resq 1          ; process group of the pipe being started

; Prompt building
hostname_buf:   resb 256
username_buf:   resb 64
prompt_build_buf: resb 1024
git_branch_buf: resb 128
git_head_buf:   resb 256
term_width:     resq 1
rprompt_buf:    resb 256

; Command timing
cmd_start_time: resq 2                  ; tv_sec, tv_nsec
cmd_end_time:   resq 2

; Command frequency tracking
cmd_freq_names: resq 128
cmd_freq_counts: resq 128
cmd_freq_count: resq 1
cmd_freq_storage: resb 8192

; Config file path
config_path:    resb 256
config_path_tmp: resb 256       ; <config_path>.tmp — atomic-write target
config_path_bak: resb 256       ; <config_path>.bak — previous good copy

; PATH exe cache file path
exec_cache_path: resb 256

; Command-line flags
login_flag:     resq 1              ; 1 if -l/--login
cmd_flag:       resq 1              ; pointer to -c command string
script_mode:    resq 1              ; 1 if invoked as `bare scriptfile` (#11)
time_flag:      resq 1              ; 1 if "time" prefix was used
git_status_cached: resb 1           ; cached git dirty result (0=clean, 1=dirty)
git_status_cache_time: resq 1       ; monotonic time of last fork check
git_root_buf:   resb 4096           ; path to git repo root (where .git/ is)
git_root_prev:  resb 4096           ; previous git root (to detect repo change)

; Previous directory for cd -
prev_dir:       resb 4096

; Prompt visible width (characters, excluding ANSI escapes)
prompt_visible_width: resq 1

; Nick expansion buffer
nick_expand_buf: resb 4096
nick_depth:      resb 1                ; nick_run_line nesting, capped

; Command substitution
subst_buf:      resb 16384
subst_tmp:      resb 16384

; Brace expansion
brace_buf:      resb 16384

; History search
search_buf:     resb 256
search_len:     resq 1
rs_skip_count:  resq 1              ; how many matches to skip (Ctrl-R again)

; Prefix history search (Up/Down with typed prefix)
hist_prefix_buf: resb 256           ; saved prefix for Up/Down search
hist_prefix_len: resq 1             ; length of prefix (0 = no prefix search)

; Inline suggestion
suggestion_buf: resb 4096
suggestion_ptr: resq 1              ; pointer to suggestion remainder
suggestion_len: resq 1              ; length of suggestion

; Undo stack (4 snapshots of line_buf)
undo_stack:     resb 16384
undo_lens:      resq 4
undo_positions: resq 4
undo_count:     resq 1

; Validation rules
valid_patterns: resq 32
valid_actions:  resb 32                 ; 0=warn, 1=confirm, 2=block
valid_count:    resq 1
valid_storage:  resb 4096

; Config save timestamp (to prevent overwriting newer config from another terminal)
config_save_time: resq 1

; Config dirty flag: set ONLY by commands that mutate config state
; (:nick/:gnick/:abbrev/:bm/:theme/:config/color-set/:save/:restore).
; save_config is a no-op when clear, so the many bares that exit
; without changing anything (shell exits, shutdown SIGTERM stampede)
; never touch ~/.barerc. A never-loaded bare (started while the file
; was missing or mid-rename) can therefore never publish its compiled
; defaults over a real config -- the repeat ".barerc nuked" incident.
config_dirty: resq 1

; Switch completion buffers
switch_cmd_buf:  resb 256               ; command name extracted from line
switch_help_buf: resb 16384             ; captured --help output
switch_tmp_buf:  resb 64                ; temp buffer for switch dedup

; Executable cache for syntax highlighting
exe_cache:      resb 65536              ; cached executable names (null-separated)
exe_cache_pos:  resq 1                  ; current write position
exe_cache_count: resq 1                 ; number of cached names

; Render buffer for batched screen output (single write per redraw)
render_buf:     resb 16384
render_pos:     resq 1
render_to_buf:  resq 1              ; flag: 1 = write prompt to render_buf
prev_cursor_row: resq 1             ; visual row offset of the cursor at the
                                    ; end of the previous full_redraw — i.e.
                                    ; where the terminal cursor actually
                                    ; sits when this redraw begins. Using
                                    ; the CURRENT r12 to compute the up-
                                    ; movement was wrong: r12 has already
                                    ; been mutated by the keystroke that
                                    ; triggered this redraw, but the
                                    ; terminal cursor still reflects the
                                    ; pre-keystroke position. Reset to 0
                                    ; on each new read_line iteration and
                                    ; SIGWINCH (cursor is at the prompt's
                                    ; first row after both events).
sigwinch_flag:  resq 1              ; set by SIGWINCH handler
tz_offset:      resq 1              ; timezone offset in seconds from UTC
shl_output_len: resq 1              ; syntax_highlight_line output length

; Logging fd. 0 = unavailable (kernel never returns 0 from open()
; while stdin is still attached). log_write_buf no-ops in that case.
log_fd_bare:    resq 1

; Session buffer
session_buf:    resb 16384

section .text
global _start

; ══════════════════════════════════════════════════════════════════════
; Entry point
; ══════════════════════════════════════════════════════════════════════
_start:
    ; Record startup time for --bench
    sub rsp, 16
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    mov rsi, rsp
    syscall
    mov rax, [rsp]
    mov [cmd_start_time], rax     ; reuse cmd_start_time for startup

    ; /tmp/bare.log is only useful when bare is running under a
    ; terminal whose stderr might be captured/scrolled away. For
    ; `echo cmd | bare` (non-interactive), stderr goes straight to the
    ; caller's terminal anyway, so the extra open is pure cost.
    ; Defer: log_open_bare moved into the interactive-init block below.
    mov rax, [rsp + 8]
    mov [cmd_start_time + 8], rax
    add rsp, 16

    ; Save environment pointer from stack
    ; Stack layout: [argc] [argv...] [NULL] [envp...] [NULL]
    mov rdi, [rsp]          ; argc
    lea rsi, [rsp + 8]      ; argv
    ; Skip past argv to envp
    lea rax, [rdi + 1]
    lea rcx, [rsi + rax*8]  ; envp
    mov [envp], rcx

    ; Parse command-line flags (-l/--login, -c "cmd")
    mov qword [login_flag], 0
    mov qword [cmd_flag], 0
    ; Login shell convention: login(1)/getty/sshd exec the shell with
    ; argv[0] starting with '-'. Detect that so a raw TTY login sources
    ; ~/.bare_profile (without it PATH (~/bin) and LS_COLORS stay unset).
    mov rax, [rsi]           ; argv[0]
    test rax, rax
    jz .argv0_login_done
    cmp byte [rax], '-'
    jne .argv0_login_done
    mov qword [login_flag], 1
.argv0_login_done:
    cmp rdi, 1
    jle .no_args
    ; Check argv[1]
    mov rax, [rsi + 8]       ; argv[1]
    test rax, rax
    jz .no_args
    cmp word [rax], '-l'
    jne .check_login_long
    cmp byte [rax + 2], 0
    je .set_login
.check_login_long:
    cmp dword [rax], '--lo'
    jne .check_help
    mov qword [login_flag], 1
    jmp .no_args
.check_help:
    cmp dword [rax], '--he'
    jne .check_bench
    ; Print help text and exit (no config save)
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [err_usage_bare]
    mov rdx, err_usage_bare_len
    syscall
    xor edi, edi
    mov rax, SYS_EXIT
    syscall

.check_bench:
    cmp dword [rax], '--be'
    jne .check_c_flag
    cmp word [rax+4], 'nc'
    jne .check_c_flag
    cmp byte [rax+6], 'h'
    jne .check_c_flag
    ; Benchmark mode: measure and print startup time
    sub rsp, 16
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    mov rsi, rsp
    syscall
    ; Calculate elapsed: (end_sec - start_sec) * 1000000 + (end_nsec - start_nsec) / 1000
    mov rax, [rsp]
    sub rax, [cmd_start_time]
    imul rax, 1000000         ; seconds to microseconds
    mov rcx, [rsp + 8]
    sub rcx, [cmd_start_time + 8]
    push rax
    mov rax, rcx
    xor edx, edx
    mov rcx, 1000
    cqo
    idiv rcx                  ; nanoseconds to microseconds
    pop rcx
    add rax, rcx              ; total microseconds
    add rsp, 16
    ; Print result
    push rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.bench_pre]
    mov rdx, .bench_pre_len
    syscall
    pop rax
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.bench_post]
    mov rdx, .bench_post_len
    syscall
    xor edi, edi
    mov rax, SYS_EXIT
    syscall
.bench_pre: db "bare startup: "
.bench_pre_len equ $ - .bench_pre
.bench_post: db " microseconds", 10
.bench_post_len equ $ - .bench_post

.check_c_flag:
    cmp word [rax], '-c'
    jne .check_script
    cmp byte [rax + 2], 0
    jne .check_script
    ; -c mode: argv[2] is the command
    mov rax, [rsi + 16]
    mov [cmd_flag], rax
    jmp .no_args

.check_script:
    ; argv[1] is something other than a recognised flag. If it doesn't
    ; start with '-', treat it as a script path: open the file, dup2
    ; it onto stdin, and let the existing non-interactive read loop
    ; consume the lines. The shebang line (#!) is skipped by the
    ; comment-skip in .main_loop. Issue isene/bare#11.
    cmp byte [rax], '-'
    je .no_args                       ; unknown flag — ignore (current behaviour)
    cmp byte [rax], 0
    je .no_args                       ; empty argv[1]
    ; Open the script file (O_RDONLY = 0).
    mov rdi, rax
    mov rax, SYS_OPEN
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js .script_open_fail
    ; Keep the script on a high fd, closed on exec (bash uses 255). It
    ; used to go onto stdin, so a command in the script read the rest
    ; of the script instead of the keyboard or the piped-in data.
    mov rdi, rax
    push rdi
    mov esi, F_DUPFD_CLOEXEC
    mov edx, 200
    mov rax, SYS_FCNTL
    syscall
    pop rdi
    test eax, eax
    js .script_keep_fd
    mov [input_fd], eax
    mov rax, SYS_CLOSE
    syscall
    jmp .script_fd_set
.script_keep_fd:
    mov [input_fd], edi
.script_fd_set:
    mov qword [script_mode], 1
    jmp .no_args

.script_open_fail:
    ; Couldn't open the file. Print a fixed-text error and exit 127.
    ; (We don't decode -errno; "cannot open script" is enough for the
    ; shebang use case where the kernel already verified the path.)
    mov rax, SYS_WRITE
    mov edi, 2
    lea rsi, [script_err_msg]
    mov rdx, script_err_msg_len
    syscall
    mov rax, SYS_EXIT
    mov edi, 127
    syscall

.set_login:
    mov qword [login_flag], 1
.no_args:

    ; Get and cache PID
    mov rax, SYS_GETPID
    syscall
    mov [my_pid], rax

    ; Initialize custom environment
    call init_env_array

    ; Cache LS_COLORS for tab-completion file coloring. Empty if unset
    ; — looker is a no-op then, falls through to default unstyled
    ; output (no extra branches in the hot tab path).
    call lscolors_init

    ; Initialize default colors
    call init_default_colors

    ; Build config file path and load config (always — nicks/abbrevs/
    ; bookmarks affect command resolution even in non-interactive mode).
    call build_config_path
    call load_config

    ; Detect stdin tty FIRST so the rest of the init can branch on it.
    ; Without this gating, `echo cmd | bare` paid for history loading,
    ; PATH cache build, and per-prompt state every invocation — putting
    ; bare ~2 orders of magnitude behind bash on the
    ; `echo cmd | shell` benchmark even though it's not a fair test of
    ; bare's interactive use case. Now non-interactive bare skips all
    ; the editline / history / completion setup.
    cmp qword [script_mode], 0     ; a script never edits lines, even
    jne .not_tty                   ; with the keyboard on stdin
    mov rax, SYS_IOCTL
    xor edi, edi
    mov esi, TCGETS
    lea rdx, [orig_termios]
    syscall
    test rax, rax
    js .not_tty
    mov qword [is_tty], 1
    jmp .tty_done
.not_tty:
    mov qword [is_tty], 0
.tty_done:

    ; Ignore SIGINT in the shell process (children will restore it).
    ; Cheap; do unconditionally.
    call setup_signals

    ; Get initial working directory (cheap getcwd; needed for $PWD even
    ; non-interactive).
    call update_cwd

    ; Initialize last_status
    mov qword [last_status], 0

    cmp qword [is_tty], 0
    je .skip_interactive_init

    ; Interactive-only init from here on. None of these have any effect
    ; on non-interactive `echo cmd | bare`: prompts aren't drawn, line
    ; editing isn't used, history isn't recalled, tab completion isn't
    ; triggered. Skipping them brings cold-start cost down dramatically.

    ; Open /tmp/bare.log for diagnostic mirroring (interactive sessions
    ; under glass need this since glass may have scrolled stderr out of
    ; view; non-interactive callers get stderr direct).
    call log_open_bare

    ; Username / hostname / timezone — only needed for the prompt.
    call init_username
    call init_hostname
    call init_timezone

    ; Save original terminal settings (only meaningful on a tty).
    call save_termios

    ; History file: load 1000 entries + index for prefix-search /
    ; suggestion. Useless without an interactive line editor.
    call build_hist_path
    call load_history

    ; PATH executable cache: try the persistent cache first (~few ms).
    ; Fall back to a full PATH scan only if the cache file is missing
    ; or invalid. Used by tab completion + syntax highlighter — neither
    ; runs in non-interactive mode.
    call build_exec_cache_path
    call load_exec_cache
    test rax, rax
    jnz .have_exe_cache
    call init_exe_cache
.have_exe_cache:

.skip_interactive_init:

    ; Handle -c command mode
    cmp qword [cmd_flag], 0
    je .no_cmd_mode
    ; Execute the command and exit
    mov rsi, [cmd_flag]
    lea rdi, [line_buf]
    xor ecx, ecx
.cmd_copy:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .cmd_exec
    inc rcx
    jmp .cmd_copy
.cmd_exec:
    mov [line_len], rcx
    mov rdi, line_buf        ; expanded per command by the chain runner
    call execute_chained_line
    mov rdi, [last_status]
    mov rax, SYS_EXIT
    syscall

.no_cmd_mode:
    ; Handle login shell: source ~/.bare_profile (simple export lines only)
    ; Skips /etc/profile and ~/.profile (bash scripts with if/then/for)
    cmp qword [login_flag], 0
    je .no_login
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .no_login
    lea rdi, [suggestion_buf]
    mov rsi, rax
    call strcpy_rsi_rdi
    lea rdi, [suggestion_buf + rax]
    lea rsi, [.bare_profile_suffix]
    call strcpy_rsi_rdi
    lea rdi, [suggestion_buf]
    call source_file
.no_login:
    jmp .past_login_data
.bare_profile_suffix: db "/.bare_profile", 0
.time_real: db 10, "real    "
.time_real_len equ $ - .time_real
.time_dot: db "."
.time_suffix: db "s", 10
.time_suffix_len equ $ - .time_suffix

.past_login_data:

    ; Show random tip on startup (~30% chance)
    cmp qword [is_tty], 0
    je .no_tip
    test qword [config_flags], (1 << CFG_SHOW_TIPS)
    jz .no_tip
    ; Use PID as pseudo-random source
    mov rax, [my_pid]
    xor edx, edx
    mov rcx, 10
    div rcx                  ; rdx = pid % 10
    cmp rdx, 3               ; show if remainder < 3 (~30%)
    jge .no_tip
    ; Pick tip: pid % tip_count
    mov rax, [my_pid]
    xor edx, edx
    mov rcx, tip_count
    div rcx
    mov rsi, [tip_table + rdx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    syscall
.no_tip:

; ── Main loop ────────────────────────────────────────────────────────
    ; Make sure we're in raw mode before the first prompt so the
    ; ensure_col_zero DSR query response stays out of the terminal echo.
    cmp qword [is_tty], 0
    je .main_loop
    call enable_raw_mode
.main_loop:
    cmp qword [job_count], 0
    je .no_reap
    call reap_jobs
.no_reap:
    ; Print prompt (tty only)
    cmp qword [is_tty], 0
    je .no_prompt
    ; Check if stdin has buffered data (multiline paste detection)
    ; If data is waiting, skip prompt to avoid clutter during paste
    sub rsp, 8
    mov qword [rsp], 0
    mov rax, SYS_IOCTL
    xor edi, edi             ; stdin
    mov esi, 0x541B          ; FIONREAD
    mov rdx, rsp
    syscall
    mov rax, [rsp]
    add rsp, 8
    test rax, rax
    jnz .no_prompt           ; data waiting = paste in progress, skip prompt
    ; ensure_col_zero (ESC[6n cursor query) removed: response can arrive
    ; after our poll timeout and leak into the next read as ^[[N;MR. The
    ; cost is that commands without a trailing newline let the prompt
    ; share their last line; almost everything ends with \n anyway.
    call print_prompt
.no_prompt:

    ; Read a line of input (with line editing)
    call read_line
    test rax, rax
    js .eof                 ; negative = EOF (Ctrl-D)

    ; Skip empty lines
    mov rsi, line_buf
    call skip_spaces
    cmp byte [rsi], 0
    je .main_loop
    cmp byte [rsi], 10
    je .main_loop
    ; Skip comment lines (and shebang). A line whose first non-space
    ; char is '#' is a comment in script mode. Interactively the user
    ; rarely types '#' as a real command, so skipping it is harmless
    ; and matches every other shell. Issue isene/bare#11.
    cmp byte [rsi], '#'
    je .main_loop

    ; History expansion (!!, !N, !-N) - must be before add_history
    ; so the expanded form is stored, not the raw "!!" text
    call expand_history

    ; Add to history
    call add_history

    ; $(...), ~, $VAR, {a,b} and gnicks are expanded per command by
    ; execute_chained_line (expand_segment), after the line is split.

    ; Check for "time " prefix
    mov qword [time_flag], 0
    cmp dword [line_buf], 'time'
    jne .no_time_prefix
    cmp byte [line_buf + 4], ' '
    jne .no_time_prefix
    mov qword [time_flag], 1
    ; Shift line_buf left by 5 to remove "time "
    lea rsi, [line_buf + 5]
    lea rdi, [line_buf]
    call strcpy_rsi_rdi
    mov [line_len], rax
.no_time_prefix:

    ; Record start time: for `time`, and for the slow-command notice
    ; and right prompt, which only the interactive shell shows
    cmp qword [is_tty], 0
    jne .rec_start
    cmp qword [time_flag], 0
    je .no_rec_start
.rec_start:
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    lea rsi, [cmd_start_time]
    syscall
.no_rec_start:

    ; Execute the line (handles chains, pipes, background)
    mov byte [chain_abort], 0
    mov rdi, line_buf
    call execute_chained_line
    ; A script or piped-in commands stop at Ctrl-C, as in bash; only
    ; the interactive shell goes on to the next prompt.
    cmp qword [is_tty], 0
    jne .no_script_abort
    cmp byte [chain_abort], 0
    je .no_script_abort
    mov edi, 130
    mov rax, SYS_EXIT
    syscall
.no_script_abort:

    ; If "time" was used, print elapsed
    cmp qword [time_flag], 0
    je .no_time_output
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    lea rsi, [cmd_end_time]
    syscall
    ; Calculate and print
    mov rax, [cmd_end_time]
    sub rax, [cmd_start_time]
    mov rcx, [cmd_end_time + 8]
    sub rcx, [cmd_start_time + 8]
    jns .time_no_borrow
    dec rax
    add rcx, 1000000000
.time_no_borrow:
    push rcx
    push rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.time_real]
    mov rdx, .time_real_len
    syscall
    pop rax
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.time_dot]
    mov rdx, 1
    syscall
    pop rax                   ; nanoseconds
    xor edx, edx
    mov rcx, 1000000
    div rcx                   ; milliseconds
    ; Pad to 3 digits
    lea rdi, [num_buf]
    mov byte [num_buf], '0'
    mov byte [num_buf+1], '0'
    mov byte [num_buf+2], '0'
    cmp rax, 100
    jge .time_ms3
    cmp rax, 10
    jge .time_ms2
    lea rdi, [num_buf + 2]
    jmp .time_ms3
.time_ms2:
    lea rdi, [num_buf + 1]
.time_ms3:
    call itoa
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    mov rdx, 3
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.time_suffix]
    mov rdx, .time_suffix_len
    syscall
.no_time_output:

    ; Interactive only: a script printed "[bare] Command took 5s" into
    ; its output, and stat'ed ~/.pointer/lastdir after every line.
    cmp qword [is_tty], 0
    je .main_loop
    ; Record end time and show duration
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    lea rsi, [cmd_end_time]
    syscall
    call show_cmd_duration
    call show_rprompt

    ; Check ~/.pointer/lastdir for file manager auto-cd
    call check_lastdir

    jmp .main_loop

.eof:
    ; Save config + history only when interactive — non-interactive runs
    ; never modified either, so the rename dance is pure waste.
    cmp qword [is_tty], 0
    je .eof_non_interactive
    call save_config
    call save_history
    call restore_termios
    call write_nl
.eof_non_interactive:
    mov rdi, [last_status]
    mov rax, SYS_EXIT
    syscall

; ══════════════════════════════════════════════════════════════════════
; ensure_col_zero: ensure the next prompt starts at column 0 even when
; the previous command's output didn't end with a newline. Sends a
; DSR cursor-position query (ESC[6n), reads back the response with a
; short poll timeout, parses the column out of "ESC[<row>;<col>R" and
; emits a newline if col != 1.
;
; Trade-off: in raw mode we read whatever stdin currently holds, so a
; user keystroke that happens in the microsecond gap can end up in
; this read. The bytes we don't recognise as part of the response are
; dropped — annoying in the worst case, never wrong in the common
; case (no key pressed between command exit and next prompt).
;
; Skipped when we are not on a TTY (eg. running under a pipe) since
; the response would never come.
; ══════════════════════════════════════════════════════════════════════
ensure_col_zero:
    cmp qword [is_tty], 0
    je .ecz_done
    push rbx
    push r12
    ; Send ESC[6n
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.ecz_query]
    mov rdx, 4
    syscall
    ; Poll stdin briefly for the response
    sub rsp, 16
    mov dword [rsp], 0
    mov word [rsp + 4], POLLIN
    mov word [rsp + 6], 0
    mov rax, SYS_POLL
    lea rdi, [rsp]
    mov rsi, 1
    mov rdx, 50               ; 50 ms is plenty for a local terminal
    syscall
    add rsp, 16
    test rax, rax
    jle .ecz_pop
    ; Read what arrived (cap at 32 bytes — we only need the response)
    sub rsp, 40
    mov rax, SYS_READ
    xor edi, edi
    mov rsi, rsp
    mov rdx, 32
    syscall
    test rax, rax
    jle .ecz_pop_buf
    mov rcx, rax              ; bytes read
    xor ebx, ebx              ; scan position
.ecz_find_esc:
    cmp rbx, rcx
    jge .ecz_pop_buf
    cmp byte [rsp + rbx], 27
    je .ecz_check_lbr
    inc rbx
    jmp .ecz_find_esc
.ecz_check_lbr:
    inc rbx
    cmp rbx, rcx
    jge .ecz_pop_buf
    cmp byte [rsp + rbx], '['
    jne .ecz_find_esc
    inc rbx
    ; Walk past the row digits to ';'
.ecz_skip_row:
    cmp rbx, rcx
    jge .ecz_pop_buf
    cmp byte [rsp + rbx], ';'
    je .ecz_at_col
    inc rbx
    jmp .ecz_skip_row
.ecz_at_col:
    inc rbx
    xor eax, eax
.ecz_col_digit:
    cmp rbx, rcx
    jge .ecz_have_col
    movzx edx, byte [rsp + rbx]
    cmp dl, '0'
    jb .ecz_have_col
    cmp dl, '9'
    ja .ecz_have_col
    imul eax, 10
    sub edx, '0'
    add eax, edx
    inc rbx
    jmp .ecz_col_digit
.ecz_have_col:
    cmp eax, 1
    jle .ecz_pop_buf
    add rsp, 40
    call write_nl
    pop r12
    pop rbx
    ret
.ecz_pop_buf:
    add rsp, 40
.ecz_pop:
    pop r12
    pop rbx
.ecz_done:
    ret
.ecz_query: db 27, "[6n"

; ══════════════════════════════════════════════════════════════════════
; Print prompt: "bare> " with colors
; ══════════════════════════════════════════════════════════════════════
print_prompt:
    jmp print_prompt_dynamic

; ══════════════════════════════════════════════════════════════════════
; Read line with basic editing (backspace, Ctrl-C, Ctrl-D, history, tab)
; Returns: rax = length (negative on EOF)
; Line stored in line_buf, null-terminated
; ══════════════════════════════════════════════════════════════════════
read_line:
    push rbx
    push r12
    push r13

    ; If not a tty, read a full line at once
    cmp qword [is_tty], 0
    jne .rl_interactive

    ; Non-interactive: read until newline or EOF
    xor r12d, r12d
    cmp byte [stdin_seekable], 0     ; 0 = not yet known
    jne .rl_seek_known
    mov rax, SYS_LSEEK
    mov edi, [input_fd]
    xor esi, esi
    mov edx, 1                       ; SEEK_CUR
    syscall
    mov byte [stdin_seekable], 2     ; 2 = a pipe
    test rax, rax
    js .rl_seek_known
    mov byte [stdin_seekable], 1     ; 1 = a file
.rl_seek_known:
    cmp byte [stdin_seekable], 1
    jne .rl_pipe_read
    ; A script file: read a block, keep its first line and seek back to
    ; just after it, so a command that reads stdin still gets the rest.
    ; Two syscalls a line; it was one per byte. A pipe cannot seek, so
    ; it keeps the byte reads, as in bash.
    mov rax, SYS_READ
    mov edi, [input_fd]
    lea rsi, [line_buf]
    mov edx, 16382
    syscall
    test rax, rax
    jle .rl_pipe_eof
    xor ecx, ecx
.rl_blk_scan:
    cmp rcx, rax
    jae .rl_blk_noeol
    cmp byte [line_buf + rcx], 10
    je .rl_blk_eol
    inc rcx
    jmp .rl_blk_scan
.rl_blk_eol:
    mov r12, rcx
    lea rsi, [rcx + 1]
    sub rsi, rax                     ; minus the bytes after the newline
    jz .rl_pipe_done
    mov rax, SYS_LSEEK
    mov edi, [input_fd]
    mov edx, 1                       ; SEEK_CUR
    syscall
    jmp .rl_pipe_done
.rl_blk_noeol:
    mov r12, rax                     ; last line has no newline
    jmp .rl_pipe_done
.rl_pipe_read:
    mov rax, SYS_READ
    mov edi, [input_fd]
    lea rsi, [line_buf + r12]
    mov rdx, 1
    syscall
    test rax, rax
    jle .rl_pipe_eof
    cmp byte [line_buf + r12], 10
    je .rl_pipe_done
    inc r12
    cmp r12, 16382
    jl .rl_pipe_read
.rl_pipe_done:
    mov byte [line_buf + r12], 0
    mov [line_len], r12
    mov rax, r12
    pop r13
    pop r12
    pop rbx
    ret
.rl_pipe_eof:
    test r12, r12
    jnz .rl_pipe_done
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

.rl_interactive:
    ; Enable raw mode for char-by-char input
    call enable_raw_mode

    xor r12d, r12d            ; cursor position
    mov qword [line_len], 0
    mov qword [prev_cursor_row], 0   ; cursor sits at end of prompt = row 0
    ; Force a full redraw on the first keystroke — terminal state
    ; (cursor row/col, anchor freshness, prompt presence) is unknown
    ; on entry. After the first full render, full_redraw can switch
    ; to the partial path for subsequent keystrokes.
    mov qword [needs_full_redraw], 1
    mov qword [prev_line_len], 0

    ; Reset history browsing position
    mov rax, [hist_count]
    mov [hist_pos], rax

.read_char:
    ; Read one byte
    mov rax, SYS_READ
    xor edi, edi            ; stdin
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    ; Check for EINTR from SIGWINCH
    cmp rax, -4              ; EINTR
    jne .not_eintr
    cmp qword [sigwinch_flag], 0
    je .read_char            ; spurious EINTR, retry
    mov qword [sigwinch_flag], 0
    ; Terminal resized: clear screen, home, re-print the prompt (row 0
    ; again), then redraw the line.
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.winch_seq]
    mov rdx, .winch_seq_len
    syscall
    mov qword [prev_cursor_row], 0
    call print_prompt
    ; Terminal width may have changed; partial-redraw's row/col math
    ; would be wrong against the stale prev_line_buf snapshot.
    mov qword [needs_full_redraw], 1
    call full_redraw
    jmp .read_char
.winch_seq: db 27, "[2J", 27, "[H" ; clear screen + home
.winch_seq_len equ $ - .winch_seq
.not_eintr:
    test rax, rax
    jle .read_err_or_eof

    movzx eax, byte [tmp_buf]
    jmp .read_have_byte

.read_err_or_eof:
    ; -EAGAIN means a child process left O_NONBLOCK set on the tty's
    ; shared open-file description (e.g. Ruby's read_nonblock in a
    ; picker script). That is NOT end-of-input: clear the flag with
    ; fcntl and retry, instead of treating it as EOF and exiting the
    ; shell (which took the whole terminal window down).
    cmp rax, -11             ; EAGAIN
    jne .read_eof
    mov rax, SYS_FCNTL
    xor edi, edi             ; stdin
    mov esi, 3               ; F_GETFL
    xor edx, edx
    syscall
    test rax, rax
    js .read_eof
    and eax, ~0x800          ; clear O_NONBLOCK (0o4000)
    mov edx, eax
    mov rax, SYS_FCNTL
    xor edi, edi
    mov esi, 4               ; F_SETFL
    syscall
    jmp .read_char

.read_have_byte:

    ; Clear any displayed suggestion (erase gray text)
    ; But NOT on ESC (27) - right arrow (ESC[C) needs suggestion intact
    cmp qword [suggestion_len], 0
    je .no_clear_suggest
    cmp al, 27
    je .no_clear_suggest
    push rax
    mov qword [suggestion_len], 0
    ; Clear from cursor to end of display line
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clr_eol_global]
    mov rdx, clr_eol_len
    syscall
    pop rax
.no_clear_suggest:

    ; Ctrl-D on empty line = EOF
    cmp al, 4
    je .check_eof

    ; Ctrl-C = cancel line
    cmp al, 3
    je .cancel_line

    ; Enter = done
    cmp al, 10
    je .read_done
    cmp al, 13
    je .read_done

    ; Backspace (127 or 8)
    cmp al, 127
    je .backspace
    cmp al, 8
    je .backspace

    ; Ctrl-W = delete word back
    cmp al, 23
    je .delete_word

    ; Ctrl-U = clear line
    cmp al, 21
    je .clear_line

    ; Ctrl-L = clear screen
    cmp al, 12
    je .clear_screen

    ; Ctrl-K = kill to end of line
    cmp al, 11
    je .kill_to_end

    ; Ctrl-Z = ignore at prompt (job control only during child exec)
    cmp al, 26
    je .read_char

    ; Ctrl-R = reverse history search
    cmp al, 18
    je .reverse_search

    ; Ctrl-G = edit in $EDITOR
    cmp al, 7
    je .edit_in_editor

    ; Ctrl-X = delete current history entry (browse-via-Up or suggestion)
    cmp al, 24
    je .delete_history_entry

    ; Ctrl-Y = copy line to clipboard
    cmp al, 25
    je .copy_clipboard

    ; Ctrl-_ = undo
    cmp al, 31
    je .undo_action

    ; Ctrl-A = home
    cmp al, 1
    je .home

    ; Ctrl-E = end
    cmp al, 5
    je .end_of_line

    ; Escape sequence (arrows, etc.)
    cmp al, 27
    je .escape_seq

    ; Tab = completion
    cmp al, 9
    je .handle_tab

    ; Space: check for abbreviation expansion
    cmp al, ' '
    jne .not_space
    call try_expand_abbrev
    test rax, rax
    jnz .read_char           ; abbreviation was expanded, skip normal insert
.not_space:

    ; A typed character ends any history search or browsing: the next Up
    ; searches afresh, with the line as typed as its prefix.
    mov qword [hist_prefix_len], 0
    push rax                  ; al = the typed byte
    mov rax, [hist_count]
    mov [hist_pos], rax
    pop rax

    ; Auto-pair step-over: typing the ) ] } " ' that is already under
    ; the cursor moves past it. Auto-pair put it there; inserting a
    ; second one left `echo "$(date)"` as `echo "$(date)")"`.
    test qword [config_flags], (1 << CFG_AUTO_PAIR)
    jz .no_step_over
    cmp r12, [line_len]
    jge .no_step_over
    movzx eax, byte [tmp_buf]
    cmp al, [line_buf + r12]
    jne .no_step_over
    cmp al, ')'
    je .step_over
    cmp al, ']'
    je .step_over
    cmp al, '}'
    je .step_over
    cmp al, '"'
    je .step_over
    cmp al, 0x27
    jne .no_step_over
.step_over:
    inc r12
    call full_redraw
    jmp .read_char
.no_step_over:

    ; Regular character: insert at cursor
    cmp r12, 16382
    jge .read_char          ; buffer full

    ; Shift chars right if cursor not at end
    mov rcx, [line_len]
    cmp r12, rcx
    jge .insert_at_end

    ; Shift right from end to cursor
    lea rdi, [line_buf + rcx]
    lea rsi, [line_buf + rcx - 1]
    mov rcx, [line_len]
    sub rcx, r12
.shift_right:
    mov al, [rsi]
    mov [rdi], al
    dec rsi
    dec rdi
    dec rcx
    jnz .shift_right

.insert_at_end:
    movzx eax, byte [tmp_buf]
    mov [line_buf + r12], al
    inc r12
    inc qword [line_len]

    ; Save undo state on significant edits
    call save_undo_state

    ; Auto-pair: insert closing bracket/quote after cursor
    test qword [config_flags], (1 << CFG_AUTO_PAIR)
    jz .no_auto_pair
    movzx eax, byte [tmp_buf]
    cmp al, '('
    je .auto_pair_close
    cmp al, '['
    je .auto_pair_close
    cmp al, '{'
    je .auto_pair_close
    cmp al, 0x27             ; single quote
    je .auto_pair_quote
    cmp al, '"'
    je .auto_pair_quote
    jmp .no_auto_pair

.auto_pair_close:
    ; Map ( -> ), [ -> ], { -> }
    movzx eax, byte [tmp_buf]
    cmp al, '('
    jne .apc_not_paren
    mov byte [tmp_buf + 1], ')'
    jmp .apc_insert
.apc_not_paren:
    cmp al, '['
    jne .apc_not_bracket
    mov byte [tmp_buf + 1], ']'
    jmp .apc_insert
.apc_not_bracket:
    mov byte [tmp_buf + 1], '}'
.apc_insert:
    ; Insert closing char at cursor (which is now after opening char)
    movzx eax, byte [tmp_buf + 1]
    ; Shift chars right if not at end
    mov rcx, [line_len]
    cmp r12, rcx
    jge .apc_at_end
    push rcx
    lea rdi, [line_buf + rcx]
    lea rsi, [line_buf + rcx - 1]
    mov rcx, [line_len]
    sub rcx, r12
.apc_shift:
    mov al, [rsi]
    mov [rdi], al
    dec rsi
    dec rdi
    dec rcx
    jnz .apc_shift
    pop rcx
.apc_at_end:
    movzx eax, byte [tmp_buf + 1]
    mov [line_buf + r12], al
    inc qword [line_len]
    ; Don't advance cursor - leave it between the pair
    jmp .no_auto_pair

.auto_pair_quote:
    ; Insert same char as closing
    mov rcx, [line_len]
    cmp r12, rcx
    jge .apq_at_end
    push rcx
    lea rdi, [line_buf + rcx]
    lea rsi, [line_buf + rcx - 1]
    mov rcx, [line_len]
    sub rcx, r12
.apq_shift:
    mov al, [rsi]
    mov [rdi], al
    dec rsi
    dec rdi
    dec rcx
    jnz .apq_shift
    pop rcx
.apq_at_end:
    movzx eax, byte [tmp_buf]
    mov [line_buf + r12], al
    inc qword [line_len]

.no_auto_pair:
    ; Redraw full line with syntax highlighting after each edit
    call full_redraw

    ; If cursor is at end, show inline suggestion
    mov rcx, [line_len]
    cmp r12, rcx
    jl .read_char

.show_suggestion:
    ; Show inline history suggestion (gray text after cursor)
    call find_history_suggestion
    test rax, rax
    jz .read_char
    ; Skip the suggestion when prompt + typed line + suggestion would
    ; not fit on a single visual row. The suggestion is written by a
    ; raw SYS_WRITE then reposition_cursor (CR + ESC[col]G — same-row
    ; only), so once the suggestion's auto-wrap pushes the terminal
    ; cursor down a row, every subsequent full_redraw moves up by the
    ; wrong amount and the previous prompt rows leak. Pasting a long
    ; line that history already matches would cascade into hundreds of
    ; staircase prompts. Single-row suggestions are still useful and
    ; safe; multi-row ones are off.
    push rax
    push rdx
    push r12
    mov r12, [line_len]
    call cursor_display_width   ; rax = display width of typed line
    pop r12
    mov rcx, rax                ; rcx = line display width
    pop rdx                     ; rdx = suggestion byte length
    pop rax                     ; rax = suggestion pointer
    add rcx, [prompt_visible_width]
    add rcx, rdx                ; rough total visible width
    cmp rcx, [term_width]
    jge .read_char
    ; rax = pointer to suggestion remainder, rdx = length
    ; Save suggestion for right-arrow acceptance
    mov [suggestion_ptr], rax
    mov [suggestion_len], rdx
    ; Write gray color
    push rax
    push rdx
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.suggest_color]
    mov rdx, .suggest_color_len
    syscall
    pop rdx
    pop rax
    ; Write suggestion text
    push rdx
    mov rsi, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    pop rdx
    syscall
    ; Reset color + move cursor back
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.suggest_reset]
    mov rdx, 4
    syscall
    ; Reposition cursor back to actual position
    call reposition_cursor
    jmp .read_char

.suggest_color: db 27, "[38;5;240m"
.suggest_color_len equ $ - .suggest_color
.suggest_reset: db 27, "[0m"

.backspace:
    test r12, r12
    jz .read_char           ; nothing to delete
    ; Shift chars left
    dec r12
    mov rcx, [line_len]
    dec rcx
    mov [line_len], rcx
    ; Shift left
    lea rdi, [line_buf + r12]
    lea rsi, [line_buf + r12 + 1]
    mov rcx, [line_len]
    sub rcx, r12
    jz .bs_redraw
.shift_left:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .shift_left
.bs_redraw:
    ; full_redraw handles multi-row wrapped lines correctly: moves the
    ; cursor up to the prompt's first row, ESC[J clears to end of
    ; screen, then reprints prompt + line and repositions the cursor
    ; to r12. The previous "\b ESC[K" + redraw_from_cursor path only
    ; cleared one visual row, so backspacing inside a wrapped paste
    ; produced a staircase of leftover suffix lines below the prompt.
    call full_redraw
    jmp .read_char

.delete_word:
    ; Delete back to previous space
    test r12, r12
    jz .read_char
    ; Skip spaces
.dw_skip:
    test r12, r12
    jz .dw_done
    cmp byte [line_buf + r12 - 1], ' '
    jne .dw_word
    dec r12
    dec qword [line_len]
    jmp .dw_skip
.dw_word:
    test r12, r12
    jz .dw_done
    cmp byte [line_buf + r12 - 1], ' '
    je .dw_done
    dec r12
    dec qword [line_len]
    jmp .dw_word
.dw_done:
    ; Null terminate and redraw
    mov rcx, [line_len]
    mov byte [line_buf + rcx], 0
    call full_redraw
    jmp .read_char

.clear_screen:
    ; Clear screen and repaint the prompt at the top: the cursor is on
    ; the prompt's row again.
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clear_screen_seq]
    mov rdx, clear_screen_len
    syscall
    call print_prompt
    mov qword [prev_cursor_row], 0
    ; Screen was cleared + prompt reprinted.
    ; Force a full redraw so the partial-redraw diff doesn't try to
    ; output from a stale assumed position.
    mov qword [needs_full_redraw], 1
    call full_redraw
    jmp .read_char

.clear_line:
    xor r12d, r12d
    mov qword [line_len], 0
    mov byte [line_buf], 0
    call full_redraw
    jmp .read_char

.kill_to_end:
    mov [line_len], r12
    mov byte [line_buf + r12], 0
    ; full_redraw counts rows, so a line wider than the screen is
    ; cleared on every row it took. ESC[K cleared one row only.
    call full_redraw
    jmp .read_char

; Home and End go through full_redraw too: it moves the cursor up and
; down by rows. reposition_cursor sets a column on the cursor's own row,
; which is the wrong row once the line is wider than the screen.
.home:
    xor r12d, r12d
    call full_redraw
    jmp .read_char

.end_of_line:
    mov r12, [line_len]
    call full_redraw
    jmp .read_char

.copy_clipboard:
    ; Ctrl-Y: copy line to clipboard via xclip
    cmp qword [line_len], 0
    je .read_char
    ; Fork xclip -selection clipboard, write line to its stdin
    mov rax, SYS_PIPE
    lea rdi, [pipe_fds]
    syscall
    test rax, rax
    jnz .read_char
    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .cc_child
    js .read_char
    ; Parent: write line to pipe, close
    push rax
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]      ; close read end
    syscall
    mov rax, SYS_WRITE
    mov edi, [pipe_fds + 4]  ; write end
    lea rsi, [line_buf]
    mov rdx, [line_len]
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall
    ; Don't wait (fire and forget)
    pop rax
    jmp .read_char
.cc_child:
    ; stdin = pipe read end
    mov rax, SYS_DUP2
    mov edi, [pipe_fds]
    xor esi, esi
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall
    ; exec xclip
    sub rsp, 32
    lea rax, [.cc_xclip]
    mov [rsp], rax
    lea rax, [.cc_sel_flag]
    mov [rsp + 8], rax
    lea rax, [.cc_sel_clip]
    mov [rsp + 16], rax
    mov qword [rsp + 24], 0
    mov rax, SYS_EXECVE
    lea rdi, [.cc_xclip]
    mov rsi, rsp
    lea rdx, [env_array]
    syscall
    mov rax, SYS_EXIT
    xor edi, edi
    syscall
.cc_xclip: db "/usr/bin/xclip", 0
.cc_sel_flag: db "-selection", 0
.cc_sel_clip: db "clipboard", 0

.undo_action:
    ; Ctrl-_: restore previous undo state
    mov rax, [undo_count]
    test rax, rax
    jz .read_char
    dec rax
    mov [undo_count], rax
    ; Restore line_buf from undo_stack[undo_count]
    imul rcx, rax, 4096
    lea rsi, [undo_stack + rcx]
    lea rdi, [line_buf]
    xor ecx, ecx
.ua_copy:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .ua_done
    inc rcx
    jmp .ua_copy
.ua_done:
    mov [line_len], rcx
    mov r12, [undo_positions + rax*8]
    call full_redraw
    jmp .read_char

.edit_in_editor:
    ; Ctrl-G: write line_buf to temp file, open in $EDITOR, read back
    call restore_termios
    ; Build temp file path: /tmp/bare_edit_<pid>
    lea rdi, [suggestion_buf]     ; reuse as temp path buffer
    mov dword [rdi], '/tmp'
    mov dword [rdi+4], '/bar'
    mov dword [rdi+8], 'e_ed'
    mov byte [rdi+12], 0
    ; Create/open temp file
    mov rax, SYS_OPEN
    lea rdi, [suggestion_buf]
    mov rsi, O_WRONLY | O_CREAT | O_TRUNC
    mov rdx, 0o644
    syscall
    test rax, rax
    js .eie_fail
    mov rbx, rax             ; fd
    ; Write line_buf contents
    mov rax, SYS_WRITE
    mov rdi, rbx
    lea rsi, [line_buf]
    mov rdx, [line_len]
    syscall
    ; Write newline
    mov rax, SYS_WRITE
    mov rdi, rbx
    lea rsi, [newline]
    mov rdx, 1
    syscall
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    ; Fork + exec $EDITOR
    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .eie_child
    js .eie_fail
    ; Parent: wait
    mov rbx, rax
    sub rsp, 16
    mov rdi, rbx
    lea rsi, [rsp]
    xor edx, edx
    xor r10d, r10d
    call wait4_retry
    add rsp, 16
    ; Read file back into line_buf
    mov rax, SYS_OPEN
    lea rdi, [suggestion_buf]
    xor esi, esi             ; O_RDONLY
    xor edx, edx
    syscall
    test rax, rax
    js .eie_fail
    mov rbx, rax
    mov rax, SYS_READ
    mov rdi, rbx
    lea rsi, [line_buf]
    mov rdx, 16382
    syscall
    push rax
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    pop rax
    test rax, rax
    jle .eie_fail
    ; Strip trailing newlines. The previous loop ran `dec rcx; js ...`
    ; — when the file held just "\n" (the case we always hit, because
    ; the parent always appends a newline before the fork), the loop
    ; chewed through the lone byte and underflowed rcx to -1, then
    ; wrote a zero byte at line_buf - 1 (corrupting the BSS slot just
    ; before line_buf) and stored -1 into line_len. full_redraw then
    ; tried to render 2^64 - 1 bytes, which the kernel would page-walk
    ; the whole address space for before SIGSEGV-ing. That's the
    ; "Ctrl-G freezes glass for several seconds" symptom.
    mov rcx, rax
.eie_strip:
    test rcx, rcx
    jz .eie_empty
    cmp byte [line_buf + rcx - 1], 10
    jne .eie_empty
    dec rcx
    jmp .eie_strip
.eie_empty:
    mov byte [line_buf + rcx], 0
    mov [line_len], rcx
    mov r12, rcx             ; cursor at end
    ; Re-enable raw mode and redraw
    call enable_raw_mode
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.eie_cr]
    mov rdx, 1
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clr_eol_global]
    mov rdx, clr_eol_len
    syscall
    call print_prompt
    call full_redraw
    jmp .read_char
.eie_fail:
    call enable_raw_mode
    jmp .read_char
.eie_child:
    ; Look up EDITOR env var
    mov rdi, [envp]
    call .eie_find_editor
    test rax, rax
    jnz .eie_have_editor
    lea rax, [.eie_vi]       ; fallback to /usr/bin/vi (absolute)
.eie_have_editor:
    ; rax = editor name (e.g. "vim") or absolute path. execve does NOT
    ; search PATH — it expects a fully-qualified path. If the editor
    ; name contains '/', use as-is. Otherwise resolve via find_in_path,
    ; which stores the result in exec_path.
    mov r12, rax              ; r12 = original editor name (argv[0])
    mov rsi, rax
.eie_check_slash:
    movzx ecx, byte [rsi]
    test cl, cl
    jz .eie_no_slash
    cmp cl, '/'
    je .eie_path_ready        ; absolute / relative path already
    inc rsi
    jmp .eie_check_slash
.eie_no_slash:
    ; No slash — search PATH.
    mov rdi, r12
    call find_in_path
    test rax, rax
    jz .eie_exec_fail         ; not found in PATH; surface as exit 127
    lea rax, [exec_path]
.eie_path_ready:
    ; rax = exec path (resolved or original), r12 = argv[0] name
    sub rsp, 32
    mov [rsp], r12            ; argv[0] = name as the user typed it
    lea rcx, [suggestion_buf]
    mov [rsp + 8], rcx        ; argv[1] = temp file
    mov qword [rsp + 16], 0   ; argv[2] = NULL
    mov rdi, rax
    mov rsi, rsp
    lea rdx, [env_array]
    mov rax, SYS_EXECVE
    syscall
.eie_exec_fail:
    mov rax, SYS_EXIT
    mov edi, 127
    syscall
.eie_find_editor:
    ; Search env_array for EDITOR=
    push rbx
    xor ecx, ecx
.eie_fe_loop:
    cmp rcx, [env_count]
    jge .eie_fe_none
    mov rsi, [env_array + rcx*8]
    test rsi, rsi
    jz .eie_fe_next
    cmp dword [rsi], 'EDIT'
    jne .eie_fe_next
    cmp word [rsi+4], 'OR'
    jne .eie_fe_next
    cmp byte [rsi+6], '='
    jne .eie_fe_next
    lea rax, [rsi+7]
    pop rbx
    ret
.eie_fe_next:
    inc rcx
    jmp .eie_fe_loop
.eie_fe_none:
    xor eax, eax
    pop rbx
    ret
.eie_cr: db 13
.eie_vi: db "/usr/bin/vi", 0

.delete_history_entry:
    ; Ctrl-X: drop the currently-displayed history entry from in-memory
    ; history AND rewrite the on-disk file so the deletion sticks.
    ;
    ; Two trigger contexts:
    ;   1. User browsed Up to an entry: hist_pos < hist_count, line_buf
    ;      holds the loaded entry. Delete hist_lines[hist_pos], reload
    ;      whichever entry now occupies that index (the next-newer one),
    ;      or clear the line if hist_pos has fallen off the end.
    ;   2. A history-match suggestion is on screen: suggestion_ptr is
    ;      non-zero and points into a hist_lines entry's tail. Find the
    ;      matching index, delete it, recompute and redraw the next
    ;      suggestion (.show_suggestion) for whatever's left.
    ;
    ; If neither browsing nor suggestion is active, Ctrl-X is a no-op
    ; (nothing to delete).
    cmp qword [suggestion_ptr], 0
    jne .dhe_from_suggestion
    mov rax, [hist_pos]
    cmp rax, [hist_count]
    jge .read_char                  ; not browsing, no suggestion
    ; Browse mode: rax = hist_pos = index to delete
    mov rcx, 0                      ; mode=0 → browse (reload)
    jmp .dhe_have_index

.dhe_from_suggestion:
    ; suggestion_ptr = hist_lines[i] + line_len for some i. Walk backward
    ; (most-recent-first; matches find_history_suggestion's order) to
    ; find ANY entry whose pointer + line_len equals suggestion_ptr — we
    ; only need a sample of the offending content to nuke ALL identical
    ; entries below. Same content seen via the same prefix means the
    ; user wants the suggestion gone for good, not just one occurrence
    ; whittled away while 34 duplicates still queue up behind it.
    mov rax, [hist_count]
    dec rax
    js .read_char
    mov rdx, [line_len]
.dhe_sug_loop:
    test rax, rax
    js .read_char
    mov rdi, [hist_lines + rax*8]
    test rdi, rdi
    jz .dhe_sug_next
    add rdi, rdx
    cmp rdi, [suggestion_ptr]
    je .dhe_sug_found
.dhe_sug_next:
    dec rax
    jmp .dhe_sug_loop
.dhe_sug_found:
    ; rax = a matching index. Save its full-string pointer as the
    ; "kill template", then compact hist_lines, dropping every entry
    ; that strcmp-matches the template. The hist_buf bytes themselves
    ; are not freed (no allocator), but no hist_lines slot points at
    ; them anymore so they're inert.
    mov rdx, [hist_lines + rax*8]   ; rdx = template pointer (preserved
                                    ; across strcmp via push/pop below)
    xor ecx, ecx                    ; rcx = read index
    xor r8d, r8d                      ; r8  = write index
.dhe_sug_filter:
    cmp rcx, [hist_count]
    jge .dhe_sug_filter_done
    mov rdi, [hist_lines + rcx*8]
    test rdi, rdi
    jz .dhe_sug_filter_skip
    push rcx
    push rdx
    push r8
    mov rsi, rdx
    call strcmp                     ; rax = 0 if equal (delete)
    pop r8
    pop rdx
    pop rcx
    test rax, rax
    jz .dhe_sug_filter_skip
    mov rsi, [hist_lines + rcx*8]
    mov [hist_lines + r8*8], rsi
    inc r8
.dhe_sug_filter_skip:
    inc rcx
    jmp .dhe_sug_filter
.dhe_sug_filter_done:
    mov rcx, r8
.dhe_sug_zero:
    cmp rcx, [hist_count]
    jge .dhe_sug_zero_done
    mov qword [hist_lines + rcx*8], 0
    inc rcx
    jmp .dhe_sug_zero
.dhe_sug_zero_done:
    mov [hist_count], r8
    ; hist_pos was sitting at OLD hist_count (suggestion mode = not
    ; browsing). After the compaction the OLD value is past the new
    ; end, leaving hist_lines[hist_pos..old] full of zeros — Up would
    ; then dec hist_pos through every zeroed slot and look like it's
    ; ignoring keypresses. Snap hist_pos to the new tail so the next
    ; Up enters .hp_search_back from a valid spot.
    mov [hist_pos], r8
    mov qword [hist_prefix_len], 0
    mov rsi, rdx                    ; the template: delete it from the file
    call hist_compact
    mov qword [suggestion_ptr], 0
    mov qword [suggestion_len], 0
    call full_redraw
    jmp .show_suggestion

.dhe_have_index:
    ; rax = index to delete, rcx = mode flag (0 = browse). Browse-mode
    ; deletes exactly one entry — the user navigated to a specific
    ; position via Up/Down and wants that particular instance gone, not
    ; all duplicates of its content.
    push rcx                        ; preserve mode across shift
    mov r9, [hist_lines + rax*8]    ; the line being deleted (its bytes
                                    ; stay in hist_buf until overwritten)
    mov rcx, rax
    inc rax
.dhe_shift:
    cmp rax, [hist_count]
    jge .dhe_shift_done
    mov rdi, [hist_lines + rax*8]
    mov [hist_lines + rcx*8], rdi
    inc rax
    inc rcx
    jmp .dhe_shift
.dhe_shift_done:
    dec qword [hist_count]
    mov qword [hist_lines + rcx*8], 0
    ; Persist: rebuild the file from the file, minus this line. Memory
    ; is never written over the file: other terminals' lines live there.
    mov rsi, r9
    call hist_compact
    mov qword [suggestion_ptr], 0
    mov qword [suggestion_len], 0
    pop rcx
    jmp .dhe_browse_reload

.dhe_browse_reload:
    ; Browse mode: hist_pos still points at the same index, which now
    ; holds the entry that was one slot newer (or is past the end).
    mov rax, [hist_pos]
    cmp rax, [hist_count]
    jge .dhe_clear
    mov rsi, [hist_lines + rax*8]
    test rsi, rsi
    jz .dhe_clear
    lea rdi, [line_buf]
    xor ecx, ecx
.dhe_load:
    mov al, [rsi + rcx]
    test al, al
    jz .dhe_loaded
    mov [rdi + rcx], al
    inc rcx
    cmp rcx, 16382
    jge .dhe_loaded
    jmp .dhe_load
.dhe_loaded:
    mov byte [rdi + rcx], 0
    mov [line_len], rcx
    mov r12, rcx
    call full_redraw
    jmp .read_char

.dhe_clear:
    ; Past end of (now-shorter) history: clear line, leave hist_pos at
    ; hist_count so the next Up restarts from the (new) tail.
    mov rax, [hist_count]
    mov [hist_pos], rax
    xor r12d, r12d
    mov qword [line_len], 0
    mov byte [line_buf], 0
    call full_redraw
    jmp .read_char

.reverse_search:
    ; Ctrl-R: incremental reverse history search
    ; Show "(reverse-i-search)': " prompt, read chars, filter history
    push r12                 ; save cursor pos
    mov qword [search_len], 0
    mov byte [search_buf], 0

.rs_redraw:
    ; Move to beginning of line and clear
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.rs_cr]
    mov rdx, 1
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clr_eol_global]
    mov rdx, clr_eol_len
    syscall
    ; Print search prompt
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.rs_prompt]
    mov rdx, .rs_prompt_len
    syscall
    ; Print search string
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [search_buf]
    mov rdx, [search_len]
    syscall
    ; Print ': and matching history entry
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.rs_sep]
    mov rdx, 3
    syscall
    ; Find matching history entry
    call find_reverse_match
    test rax, rax
    jz .rs_no_match
    ; Print the match
    push rax
    mov rdi, rax
    call strlen
    mov rdx, rax
    pop rsi
    mov rax, SYS_WRITE
    mov rdi, 1
    syscall
.rs_no_match:

.rs_read_key:
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    test rax, rax
    jle .rs_cancel

    movzx eax, byte [tmp_buf]

    ; Enter: accept the match
    cmp al, 10
    je .rs_accept
    cmp al, 13
    je .rs_accept

    ; Ctrl-G or Escape: cancel
    cmp al, 7
    je .rs_cancel
    cmp al, 27
    je .rs_cancel

    ; Ctrl-C: cancel
    cmp al, 3
    je .rs_cancel

    ; Backspace: remove last search char
    cmp al, 127
    je .rs_backspace
    cmp al, 8
    je .rs_backspace

    ; Ctrl-R again: search for next match (older)
    cmp al, 18
    je .rs_next

    ; Regular char: add to search
    cmp al, 32
    jl .rs_read_key          ; ignore other control chars
    mov rcx, [search_len]
    cmp rcx, 250
    jge .rs_read_key
    mov [search_buf + rcx], al
    inc rcx
    mov [search_len], rcx
    mov byte [search_buf + rcx], 0
    mov qword [rs_skip_count], 0  ; reset skip on new char
    jmp .rs_redraw

.rs_backspace:
    mov rcx, [search_len]
    test rcx, rcx
    jz .rs_read_key
    dec rcx
    mov [search_len], rcx
    mov byte [search_buf + rcx], 0
    mov qword [rs_skip_count], 0
    jmp .rs_redraw

.rs_next:
    ; Search for next older match
    inc qword [rs_skip_count]
    jmp .rs_redraw

.rs_accept:
    ; Copy matching history entry to line_buf
    call find_reverse_match
    test rax, rax
    jz .rs_cancel
    mov rsi, rax
    lea rdi, [line_buf]
    xor ecx, ecx
.rs_copy:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .rs_copy_done
    inc rcx
    jmp .rs_copy
.rs_copy_done:
    mov [line_len], rcx
    pop r12                  ; restore saved cursor
    mov r12, rcx             ; cursor at end
    ; Redraw normal prompt + line
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.rs_cr]
    mov rdx, 1
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clr_eol_global]
    mov rdx, clr_eol_len
    syscall
    call print_prompt
    call full_redraw
    jmp .read_char

.rs_cancel:
    pop r12                  ; restore cursor
    ; Redraw normal prompt + line
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.rs_cr]
    mov rdx, 1
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clr_eol_global]
    mov rdx, clr_eol_len
    syscall
    call print_prompt
    call full_redraw
    jmp .read_char

.rs_cr: db 13
.rs_prompt: db "(reverse-i-search)`"
.rs_prompt_len equ $ - .rs_prompt
.rs_sep: db "': "

.escape_seq:
    ; Read next two bytes for arrow keys etc.
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    test rax, rax
    jle .read_char
    cmp byte [tmp_buf], '['
    je .esc_bracket
    ; ESC O = application mode cursor keys (same as ESC [)
    cmp byte [tmp_buf], 'O'
    je .esc_bracket
    ; Alt+key: ESC followed by a letter (not [ or O)
    cmp byte [tmp_buf], 'f'
    je .word_forward
    cmp byte [tmp_buf], 'b'
    je .word_backward
    cmp byte [tmp_buf], 'd'
    je .read_char             ; Alt-d: ignore (kitty split)
    ; OSC / DCS / SOS / PM / APC: drain until ESC \ (ST) or BEL (0x07).
    ; Background commands like vim emit OSC titles whose payload would
    ; otherwise leak into the line buffer.
    cmp byte [tmp_buf], ']'
    je .esc_drain_st
    cmp byte [tmp_buf], 'P'
    je .esc_drain_st
    cmp byte [tmp_buf], 'X'
    je .esc_drain_st
    cmp byte [tmp_buf], '^'
    je .esc_drain_st
    cmp byte [tmp_buf], '_'
    je .esc_drain_st
    ; Unknown ESC sequence: discard
    jmp .read_char

.esc_drain_st:
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    test rax, rax
    jle .read_char
    cmp byte [tmp_buf], 0x07          ; BEL also terminates OSC
    je .read_char
    cmp byte [tmp_buf], 27            ; ESC \ (ST)?
    jne .esc_drain_st
    ; Saw ESC inside the payload; consume the following byte ('\\' or other)
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    jmp .read_char

.esc_bracket:
    ; Read first byte after ESC[. If it is a final byte (0x40..0x7E),
    ; the sequence is parameter-less (e.g. plain arrows). Otherwise it
    ; is a parameter byte and we must collect until a final byte arrives,
    ; then dispatch on the params + final byte. This is required so that
    ; multi-digit responses from background commands (cursor position
    ; reports, Device Attributes, etc.) are fully drained instead of
    ; spilling the tail into the line buffer.
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    test rax, rax
    jle .read_char

    movzx eax, byte [tmp_buf]
    cmp al, 0x40
    jb .esc_collect_params       ; param/intermediate byte
    ; Final byte with no params
    mov qword [csi_param_len], 0
    jmp .esc_dispatch

.esc_collect_params:
    ; First param byte is in tmp_buf; copy it and read until final byte.
    ; Track length in memory because syscall clobbers rcx.
    mov [csi_params], al
    mov qword [csi_param_len], 1
.esc_collect_loop:
    mov rax, [csi_param_len]
    cmp rax, 31
    jge .esc_collect_oversized
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    test rax, rax
    jle .read_char
    mov rcx, [csi_param_len]
    movzx eax, byte [tmp_buf]
    mov [csi_params + rcx], al
    inc rcx
    mov [csi_param_len], rcx
    cmp al, 0x40
    jb .esc_collect_loop
    ; Final byte landed in csi_params[csi_param_len-1]; dispatch
    jmp .esc_dispatch

.esc_collect_oversized:
    ; Too many params; consume until final byte and bail.
.esc_collect_drain:
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    test rax, rax
    jle .read_char
    cmp byte [tmp_buf], 0x40
    jb .esc_collect_drain
    jmp .read_char

.esc_dispatch:
    mov rcx, [csi_param_len]
    test rcx, rcx
    jnz .esc_dispatch_have_final
    ; No params: tmp_buf still holds the final byte
    movzx eax, byte [tmp_buf]
    jmp .esc_final_check
.esc_dispatch_have_final:
    movzx eax, byte [csi_params + rcx - 1]
.esc_final_check:
    cmp rcx, 0
    jne .esc_check_modified
    cmp al, 'A'
    je .hist_prev
    cmp al, 'B'
    je .hist_next
    cmp al, 'C'
    je .cursor_right
    cmp al, 'D'
    je .cursor_left
    cmp al, 'H'
    je .home
    cmp al, 'F'
    je .end_of_line
    jmp .read_char

.esc_check_modified:
    ; ESC[3~ (Delete key) — params="3~"
    cmp al, '~'
    jne .esc_check_arrow_mod
    cmp byte [csi_params], '3'
    je .delete_key_dispatch
    cmp rcx, 2                    ; one digit + '~'
    jne .read_char
    ; Home/End as the Linux console, tmux (1~ 4~) and rxvt (7~ 8~) send
    ; them; only xterm's ESC[H / ESC[F worked, so not on a TTY.
    cmp byte [csi_params], '1'
    je .home
    cmp byte [csi_params], '7'
    je .home
    cmp byte [csi_params], '4'
    je .end_of_line
    cmp byte [csi_params], '8'
    je .end_of_line
    jmp .read_char

.esc_check_arrow_mod:
    ; ESC[1;Mx where M is modifier digit and x is C/D/A/B.
    cmp byte [csi_params], '1'
    jne .read_char
    cmp byte [csi_params + 1], ';'
    jne .read_char
    movzx ebx, byte [csi_params + 2]
    cmp bl, '5'                   ; Ctrl
    je .esc_mod_ctrl
    cmp bl, '2'                   ; Shift
    je .esc_mod_shift
    jmp .read_char
.esc_mod_ctrl:
    cmp al, 'C'
    je .word_forward
    cmp al, 'D'
    je .word_backward
    cmp al, 'A'
    je .hist_prev
    cmp al, 'B'
    je .hist_next
    jmp .read_char
.esc_mod_shift:
    cmp al, 'C'
    je .cursor_right
    cmp al, 'D'
    je .cursor_left
    jmp .read_char

.delete_key_dispatch:
    jmp .delete_key_action

.cursor_right:
    cmp r12, [line_len]
    jge .accept_suggestion
.cr_inc:
    inc r12
    cmp r12, [line_len]
    jge .cr_redraw
    ; Skip UTF-8 continuation bytes (0x80..0xBF) so each Right press
    ; advances by exactly one codepoint — without this, ⚡ (3 UTF-8
    ; bytes) takes three presses to traverse and the cursor visibly
    ; sits in the same display column for two of them.
    movzx eax, byte [line_buf + r12]
    and al, 0xC0
    cmp al, 0x80
    je .cr_inc
.cr_redraw:
    call full_redraw
    jmp .read_char

.accept_suggestion:
    ; Accept inline suggestion if available
    mov rax, [suggestion_len]
    test rax, rax
    jz .read_char
    ; Clear the gray suggestion text first
    push rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clr_eol_global]
    mov rdx, clr_eol_len
    syscall
    pop rax
    mov rsi, [suggestion_ptr]
    ; Append suggestion to line_buf
    mov rcx, rax
    mov rdi, r12             ; cursor (= line_len)
.as_copy:
    test rcx, rcx
    jz .as_done
    cmp rdi, 16382
    jge .as_done
    movzx eax, byte [rsi]
    mov [line_buf + rdi], al
    inc rsi
    inc rdi
    inc r12
    dec rcx
    jmp .as_copy
.as_done:
    mov [line_len], r12
    mov byte [line_buf + r12], 0
    mov qword [suggestion_len], 0
    ; Clear suggestion and redraw line
    call full_redraw
    jmp .read_char

.cursor_left:
    test r12, r12
    jz .read_char
.cl_dec:
    dec r12
    test r12, r12
    jz .cl_redraw
    ; Skip UTF-8 continuation bytes so each Left press moves back by
    ; one codepoint, not by one byte.
    movzx eax, byte [line_buf + r12]
    and al, 0xC0
    cmp al, 0x80
    je .cl_dec
.cl_redraw:
    call full_redraw
    jmp .read_char

.word_forward:
    ; Alt-F / Ctrl-Right: move cursor forward to end of next word
.wf_skip_spaces:
    cmp r12, [line_len]
    jge .wf_done
    cmp byte [line_buf + r12], ' '
    jne .wf_word
    inc r12
    jmp .wf_skip_spaces
.wf_word:
    cmp r12, [line_len]
    jge .wf_done
    cmp byte [line_buf + r12], ' '
    je .wf_done
    inc r12
    ; Skip UTF-8 continuation bytes (10xxxxxx = 0x80-0xBF)
.wf_utf8:
    cmp r12, [line_len]
    jge .wf_done
    movzx eax, byte [line_buf + r12]
    and al, 0xC0
    cmp al, 0x80
    jne .wf_word
    inc r12
    jmp .wf_utf8
.wf_done:
    call full_redraw
    jmp .read_char

.word_backward:
    ; Alt-B / Ctrl-Left: move cursor backward to start of previous word
    test r12, r12
    jz .read_char
    dec r12
    ; Skip back past UTF-8 continuation bytes
.wb_utf8_back:
    test r12, r12
    jz .wb_skip_spaces
    movzx eax, byte [line_buf + r12]
    and al, 0xC0
    cmp al, 0x80
    jne .wb_skip_spaces
    dec r12
    jmp .wb_utf8_back
.wb_skip_spaces:
    test r12, r12
    jz .wb_done
    cmp byte [line_buf + r12 - 1], ' '
    jne .wb_word
    dec r12
    ; Skip back past continuation bytes after space skip
.wb_sp_utf8:
    test r12, r12
    jz .wb_done
    movzx eax, byte [line_buf + r12]
    and al, 0xC0
    cmp al, 0x80
    jne .wb_skip_spaces
    dec r12
    jmp .wb_sp_utf8
.wb_word:
    test r12, r12
    jz .wb_done
    cmp byte [line_buf + r12 - 1], ' '
    je .wb_done
    dec r12
    ; Skip back past continuation bytes
.wb_wd_utf8:
    test r12, r12
    jz .wb_done
    movzx eax, byte [line_buf + r12]
    and al, 0xC0
    cmp al, 0x80
    jne .wb_word
    dec r12
    jmp .wb_wd_utf8
.wb_done:
    call full_redraw
    jmp .read_char

.delete_key:
.delete_key_action:
    ; Delete char at cursor (like forward-delete)
    mov rcx, [line_len]
    cmp r12, rcx
    jge .read_char
    ; Shift left from cursor+1
    lea rdi, [line_buf + r12]
    lea rsi, [line_buf + r12 + 1]
    mov rcx, [line_len]
    dec rcx
    mov [line_len], rcx
    sub rcx, r12
    jz .del_redraw
.del_shift:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .del_shift
.del_redraw:
    call full_redraw        ; counts rows; see .home
    jmp .read_char

.hist_prev:
    ; An untouched recalled line: carry on, with the prefix if one is set
    ; and one step back if not, as other shells do. Anything else (nothing
    ; recalled yet, or the line was edited) starts afresh from the newest
    ; entry with the line as the prefix. Typing after a recall used to walk
    ; on from the old spot and ignore what was typed (2026-11-28).
    mov rax, [hist_pos]
    cmp rax, [hist_count]
    jae .hp_fresh
    call hist_same_as_line
    jne .hp_fresh
    cmp qword [hist_prefix_len], 0
    jne .hp_have_prefix
    jmp .hp_no_prefix
.hp_fresh:
    mov rax, [hist_count]
    mov [hist_pos], rax
    mov qword [hist_prefix_len], 0
    mov rax, [line_len]
    test rax, rax
    jz .hp_no_prefix
    ; Save current line as prefix
    cmp rax, 255
    jg .hp_no_prefix
    mov [hist_prefix_len], rax
    lea rsi, [line_buf]
    lea rdi, [hist_prefix_buf]
    mov rcx, rax
.hp_save_prefix:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .hp_save_prefix
    mov byte [rdi], 0
.hp_have_prefix:
    ; Search backward for entry matching prefix
    mov rax, [hist_pos]
.hp_search_back:
    test rax, rax
    jz .read_char            ; no more history
    dec rax
    mov rsi, [hist_lines + rax*8]
    test rsi, rsi
    jz .hp_search_back
    ; Compare prefix
    lea rdi, [hist_prefix_buf]
    xor ecx, ecx
    mov rdx, [hist_prefix_len]
.hp_cmp:
    cmp rcx, rdx
    jge .hp_match             ; all prefix chars matched
    movzx ebx, byte [rdi + rcx]
    cmp bl, [rsi + rcx]
    jne .hp_search_back       ; mismatch, try older
    inc rcx
    jmp .hp_cmp
.hp_match:
    call hist_same_as_line    ; the line already reads so: nothing would
    je .hp_search_back        ; change on screen, look further back
    mov [hist_pos], rax
    call load_hist_line
    jmp .read_char

.hp_no_prefix:
    ; No prefix: plain history navigation
    cmp qword [hist_pos], 0
    je .read_char
    dec qword [hist_pos]
    call load_hist_line
    jmp .read_char

.hist_next:
    ; Check if we're doing prefix search
    cmp qword [hist_prefix_len], 0
    je .hn_no_prefix

    ; Search forward for entry matching prefix
    mov rax, [hist_pos]
.hn_search_fwd:
    inc rax
    cmp rax, [hist_count]
    jge .hn_restore_prefix    ; past end, restore original prefix
    mov rsi, [hist_lines + rax*8]
    test rsi, rsi
    jz .hn_search_fwd
    ; Compare prefix
    lea rdi, [hist_prefix_buf]
    xor ecx, ecx
    mov rdx, [hist_prefix_len]
.hn_cmp:
    cmp rcx, rdx
    jge .hn_match
    movzx ebx, byte [rdi + rcx]
    cmp bl, [rsi + rcx]
    jne .hn_search_fwd
    inc rcx
    jmp .hn_cmp
.hn_match:
    call hist_same_as_line
    je .hn_search_fwd
    mov [hist_pos], rax
    call load_hist_line
    jmp .read_char

.hn_restore_prefix:
    ; Past end of history: restore the original typed prefix
    mov [hist_pos], rax
    lea rsi, [hist_prefix_buf]
    lea rdi, [line_buf]
    mov rcx, [hist_prefix_len]
    xor eax, eax
.hn_restore:
    cmp rax, rcx
    jge .hn_restored
    movzx edx, byte [rsi + rax]
    mov [rdi + rax], dl
    inc rax
    jmp .hn_restore
.hn_restored:
    mov byte [rdi + rax], 0
    mov [line_len], rax
    mov r12, rax
    mov qword [hist_prefix_len], 0  ; clear prefix search
    call full_redraw
    jmp .read_char

.hn_no_prefix:
    ; No prefix: plain history navigation
    mov rax, [hist_pos]
    cmp rax, [hist_count]
    jge .read_char
    inc qword [hist_pos]
    mov rax, [hist_pos]
    cmp rax, [hist_count]
    jl .hn_load
    ; At end: clear line
    xor r12d, r12d
    mov qword [line_len], 0
    mov byte [line_buf], 0
    call full_redraw
    jmp .read_char
.hn_load:
    call load_hist_line
    jmp .read_char

.check_eof:
    cmp qword [line_len], 0
    jne .read_char          ; Ctrl-D with content: ignore
    call restore_termios
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

.cancel_line:
    ; Leave cancelled text visible, print newline, fresh prompt
    call write_nl
    xor r12d, r12d
    mov qword [line_len], 0
    mov byte [line_buf], 0
    mov qword [suggestion_len], 0
    call print_prompt
    jmp .read_char

.read_done:
    ; Strip trailing \r if present, then null-terminate
    mov rcx, [line_len]
    test rcx, rcx
    jz .rd_nullterm
    cmp byte [line_buf + rcx - 1], 13
    jne .rd_nullterm
    dec rcx
    mov [line_len], rcx
.rd_nullterm:
    mov byte [line_buf + rcx], 0

    ; Multi-line continuation: check if line ends with \ | && || or has unclosed quotes
    call check_continuation
    test rax, rax
    jz .rd_finish

    ; Continuation needed: print newline, show "> " prompt, keep reading
    call write_nl
    ; Print continuation prompt
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.cont_prompt]
    mov rdx, 2
    syscall
    ; Append a space to line_buf (replace the trailing \ with space if backslash continuation)
    mov rcx, [line_len]
    cmp byte [line_buf + rcx - 1], '\'
    jne .rd_no_strip_bs
    dec rcx                  ; remove trailing backslash
    mov byte [line_buf + rcx], ' '
    inc rcx
    mov [line_len], rcx
    jmp .rd_cont_read
.rd_no_strip_bs:
    ; For | && || continuation, add a space
    mov byte [line_buf + rcx], ' '
    inc rcx
    mov [line_len], rcx
.rd_cont_read:
    mov r12, rcx             ; cursor at end
    jmp .read_char

.cont_prompt: db "> "

.rd_finish:
    ; Hand the terminal off to the child with the cursor at column 0
    ; of a fresh row. Two parts:
    ;   1. r12 = line_len + full_redraw — moves the visible cursor to
    ;      end-of-line so the child doesn't inherit an in-line edit
    ;      column (when the user pressed Enter mid-line via Left).
    ;   2. CR + LF — advance to next row, column 0. raw-mode LF only
    ;      goes DOWN (no column reset); without the CR the child opens
    ;      with a stale column offset that survives e.g. vim's
    ;      alt-screen entry, leaving its visible cursor at the column
    ;      where bare's edit cursor was.
    mov r12, [line_len]
    call full_redraw
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.rd_crlf]
    mov rdx, 2
    syscall
    call restore_termios
    mov rax, [line_len]
    pop r13
    pop r12
    pop rbx
    ret
.rd_crlf: db 13, 10

.read_eof:
    call restore_termios
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ── Tab completion handler ──────────────────────────────────────────
.handle_tab:
    ; Tab completion may print candidates on a new line and rewrite
    ; the prompt, which scrolls the terminal and invalidates the
    ; partial-redraw anchor. Force the next full_redraw to take the
    ; full path so the prompt is re-emitted and the snapshot resets.
    mov qword [needs_full_redraw], 1
    ; Extract current word (from last space or beginning to cursor)
    ; Find start of current word
    mov rcx, r12
    dec rcx
.tab_find_start:
    cmp rcx, 0
    jl .tab_start_found
    cmp byte [line_buf + rcx], ' '
    je .tab_start_at
    dec rcx
    jmp .tab_find_start
.tab_start_at:
    inc rcx                 ; skip past the space
.tab_start_found:
    test rcx, rcx
    jns .tab_start_ok
    xor ecx, ecx
.tab_start_ok:
    ; rcx = start of word, r12 = cursor (end of word)
    push r14
    push r15
    mov r14, rcx            ; r14 = word start index in line_buf
    ; Copy current word to tab_word_buf
    lea rdi, [tab_word_buf]
    lea rsi, [line_buf + rcx]
    mov rdx, r12
    sub rdx, rcx
    cmp rdx, 250
    jg .tab_no_word
    ; Allow zero-length word (for subcommand completion like "git <TAB>")
    test rdx, rdx
    jnz .tab_has_word
    mov byte [tab_word_buf], 0
    jmp .tab_word_ready
.tab_has_word:
    mov rcx, rdx
.tab_copy_word:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .tab_copy_word
    mov byte [rdi], 0
.tab_word_ready:

    ; Determine if this is a command (first word) or file completion
    ; Check if r14 == 0 and no previous non-space characters
    mov rax, r14
    test rax, rax
    jz .tab_command_completion

    ; Check if everything before r14 is spaces
    xor edi, edi
.tab_check_prev:
    cmp rdi, r14
    jge .tab_command_completion
    cmp byte [line_buf + rdi], ' '
    jne .tab_file_completion
    inc rdi
    jmp .tab_check_prev

.tab_command_completion:
    ; Check for $VAR even in command position
    cmp byte [tab_word_buf], 0x24
    je .tab_var_completion
    ; Check for :command completion
    cmp byte [tab_word_buf], ':'
    je .tab_colon_completion
    ; If word contains '/', use file completion (./cmd, ../dir, /path)
    lea rsi, [tab_word_buf]
.tab_cmd_slash_check:
    movzx eax, byte [rsi]
    test al, al
    jz .tab_cmd_no_slash
    cmp al, '/'
    je .tab_file_completion
    inc rsi
    jmp .tab_cmd_slash_check
.tab_cmd_no_slash:
    ; Search PATH directories for matches
    lea rdi, [tab_word_buf]
    call tab_complete_command
    ; If PATH yielded nothing, fall back to cwd entries so things like
    ; "Main<TAB>" work when there is a Main/ directory in the cwd.
    cmp qword [tab_count], 0
    jne .tab_process_results
    lea rdi, [tab_word_buf]
    call tab_complete_file
    jmp .tab_process_results

.tab_colon_completion:
    lea rdi, [tab_word_buf]
    call tab_complete_colon
    jmp .tab_process_results

.tab_file_completion:
    ; Check for $VAR completion (0x24 = ASCII dollar sign; '$' in NASM means current address)
    cmp byte [tab_word_buf], 0x24
    je .tab_var_completion

    ; Check for switch completion (-<TAB> or --<TAB>)
    cmp byte [tab_word_buf], '-'
    jne .tab_not_switch
    call tab_complete_switch
    cmp qword [tab_count], 0
    jnz .tab_process_results
.tab_not_switch:

    ; Check for subcommand completion (git, apt, cargo, etc.)
    call check_subcommand_completion
    test rax, rax
    jnz .tab_process_results

    ; Search current directory for file matches
    lea rdi, [tab_word_buf]
    call tab_complete_file
    jmp .tab_process_results

.tab_var_completion:
    lea rdi, [tab_word_buf]
    call tab_complete_var
    jmp .tab_process_results

.tab_process_results:
    ; Sort results alphabetically
    call sort_tab_results

    mov rax, [tab_count]
    test rax, rax
    jz .tab_done            ; no matches

    cmp rax, 1
    jne .tab_multiple

    ; Exactly one match: complete the word
    ; Find the common prefix length (match length) beyond what user typed
    mov rsi, [tab_results]  ; pointer to the match
    lea rdi, [tab_word_buf]
    ; Find length of the match
    push rsi
    mov rdi, rsi
    call strlen
    mov rcx, rax            ; match length
    pop rsi

    ; Find the prefix (word) length
    lea rdi, [tab_word_buf]
    push rcx
    call strlen
    mov rdx, rax            ; prefix length
    pop rcx

    ; Insert remaining chars: match[prefix_len..match_len]
    sub rcx, rdx            ; chars to insert
    jle .tab_add_space
    add rsi, rdx            ; point to remaining chars ("ME" for $HOME)
    ; Insert chars into line_buf at cursor
.tab_insert_loop:
    test rcx, rcx
    jz .tab_add_space
    movzx eax, byte [rsi]
    ; Escape spaces with backslash
    cmp al, ' '
    jne .tab_no_escape
    cmp r12, 16380
    jge .tab_add_space
    mov byte [line_buf + r12], '\'
    inc r12
    inc qword [line_len]
.tab_no_escape:
    mov [line_buf + r12], al
    inc r12
    inc qword [line_len]
    inc rsi
    dec rcx
    jmp .tab_insert_loop

.tab_add_space:
    ; Check if match is a directory: add '/' instead of ' '
    movzx eax, byte [tab_types]
    cmp al, 4
    je .tab_add_slash
    ; d_type unknown (0) or symlink (10): stat to check if directory
    cmp al, 10
    je .tab_stat_check
    test al, al
    jnz .tab_add_sp
.tab_stat_check:
    ; Stat the completed word to see if it's a directory
    mov byte [line_buf + r12], 0  ; null-terminate temporarily
    sub rsp, 144
    mov rax, SYS_STAT
    lea rdi, [line_buf + r14]     ; full word from word start
    mov rsi, rsp
    syscall
    test rax, rax
    js .tab_stat_fail
    mov eax, [rsp + 24]          ; st_mode
    and eax, 0o170000            ; S_IFMT mask
    cmp eax, 0o040000            ; S_IFDIR
    je .tab_stat_dir
.tab_stat_fail:
    add rsp, 144
    jmp .tab_add_sp
.tab_stat_dir:
    add rsp, 144
.tab_add_slash:
    mov byte [line_buf + r12], '/'
    inc r12
    inc qword [line_len]
    jmp .tab_space_done
.tab_add_sp:
    ; Add a trailing space
    mov byte [line_buf + r12], ' '
    inc r12
    inc qword [line_len]
.tab_space_done:
    ; Null-terminate and redraw with highlighting
    mov rcx, [line_len]
    mov byte [line_buf + rcx], 0
    call full_redraw
    jmp .tab_done

.tab_multiple:
    ; ── Interactive tab cycling ──
    xor r15d, r15d             ; r15 = current selection index

.tab_cycle_redraw:
    ; Refresh prompt + previewed line FIRST so the candidate list
    ; that follows isn't wiped by full_redraw's ESC[J. Then save
    ; cursor at end of prompt, drop a newline, print candidates
    ; underneath, and restore cursor back to the prompt line.
    call .tab_preview_selection
    ; Force a full redraw on every cycle iteration: each redraw is
    ; followed by manually printing the candidate list below, which
    ; the partial-redraw path doesn't know about. Without this, the
    ; second cycle (after partial cleared needs_full_redraw) would
    ; leave stale candidate output below the line.
    mov qword [needs_full_redraw], 1
    call full_redraw
    call write_nl
    mov qword [tab_list_cells], 0
    ; completion_limit names are listed at a time (0 = all of them): the
    ; page that has the selected one, so tabbing on brings the next page.
    ; It used to list the first page only, whatever was selected.
    xor ecx, ecx
    mov rax, [tab_count]
    mov rdi, [completion_limit]
    test rdi, rdi
    jz .tab_page_set
    mov rax, r15
    xor edx, edx
    div rdi
    imul rax, rdi
    mov rcx, rax                 ; the page's first name
    add rax, rdi                 ; and the one behind its last
    cmp rax, [tab_count]
    jbe .tab_page_set
    mov rax, [tab_count]
.tab_page_set:
    mov [tab_page_first], rcx
    mov [tab_page_end], rax
.tab_cycle_print:
    cmp rcx, [tab_page_end]
    jge .tab_cycle_printed
    push rcx
    ; Check if this is the selected item
    cmp rcx, r15
    jne .tab_cycle_normal
    ; Highlight: reverse video
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.tab_hl_on]
    mov rdx, .tab_hl_on_len
    syscall
    jmp .tab_cycle_name
.tab_cycle_normal:
    ; Look up LS_COLORS for this entry. Pass d_type via sil and the
    ; FULL path (tab_results[rcx]) so suffix-match (`*.tar`, `*README`)
    ; sees the filename. If lookup returns nothing, emit the legacy
    ; dim-gray that bare used pre-LS_COLORS so the strip stays readable.
    mov rcx, [rsp]
    movzx esi, byte [tab_types + rcx]
    mov rdi, [tab_results + rcx*8]
    call lscolors_color_for_entry
    test rax, rax
    jnz .tab_color_lscolors
    ; Fallback: dim gray for everything (matches old "default" path).
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.tab_hl_dim]
    mov rdx, .tab_hl_dim_len
    syscall
    jmp .tab_cycle_name
.tab_color_lscolors:
    ; rax = ptr to LS_COLORS value (e.g. "38;5;111;1"), rdx = its length.
    ; Wrap with "\033[" + value + "m". Build into tmp_buf so it's one
    ; SYS_WRITE.
    push rax
    push rdx
    lea rdi, [tmp_buf]
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    add rdi, 2
    pop rdx
    pop rsi                          ; value ptr
    mov rcx, rdx
.tab_color_copy:
    test rcx, rcx
    jz .tab_color_copy_done
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jmp .tab_color_copy
.tab_color_copy_done:
    mov byte [rdi], 'm'
    inc rdi
    lea rsi, [tmp_buf]
    mov rdx, rdi
    sub rdx, rsi
    mov rax, SYS_WRITE
    mov rdi, 1
    syscall
.tab_cycle_name:
    mov rcx, [rsp]
    mov rsi, [tab_results + rcx*8]
    ; Display only the basename — when the user typed a path prefix,
    ; tab_results stores the full path so completion can replace the
    ; whole token, but printing it on-screen for every match makes the
    ; suggestion strip useless (one or two suggestions fill the row).
    ; Scan for the last '/' and start the displayed string after it.
    mov r8, rsi                        ; r8 = walker
.tab_basename_scan:
    movzx eax, byte [r8]
    test al, al
    jz .tab_basename_done
    cmp al, '/'
    jne .tab_basename_next
    lea rsi, [r8 + 1]                  ; rsi advances to char after '/'
.tab_basename_next:
    inc r8
    jmp .tab_basename_scan
.tab_basename_done:
    mov rdi, rsi
    call strlen
    mov rdx, rax
    ; cells = bytes that do not continue a UTF-8 character, + 2 spaces
    xor ecx, ecx
    xor r8d, r8d
.tab_cells:
    cmp rcx, rdx
    jae .tab_cells_done
    mov al, [rsi + rcx]
    and al, 0xC0
    cmp al, 0x80
    je .tab_cells_next
    inc r8
.tab_cells_next:
    inc rcx
    jmp .tab_cells
.tab_cells_done:
    add r8, 2
    add [tab_list_cells], r8
    mov rax, SYS_WRITE
    mov rdi, 1
    syscall
    ; Reset color
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.tab_hl_off]
    mov rdx, 4
    syscall
    ; Space separator
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.tab_sep]
    mov rdx, 2
    syscall
    pop rcx
    inc rcx
    jmp .tab_cycle_print
.tab_hl_on: db 27, "[7m"            ; reverse video
.tab_hl_on_len equ $ - .tab_hl_on
.tab_hl_dim: db 27, "[38;5;245m"    ; gray
.tab_hl_dim_len equ $ - .tab_hl_dim
.tab_hl_off: db 27, "[0m"
.tab_sep: db "  "
.tab_color_dir_seq: db 27, "[38;5;111;1m"    ; blue bold (matching LS_COLORS di=)
.tab_color_dir_len equ $ - .tab_color_dir_seq
.tab_color_link_seq: db 27, "[38;5;248;1m"   ; gray bold (matching LS_COLORS ln=)
.tab_color_link_len equ $ - .tab_color_link_seq

.tab_cycle_printed:
    ; Names the limit left out of this page: say how many, as "+11".
    mov rax, [tab_count]
    sub rax, [tab_page_end]
    add rax, [tab_page_first]
    jz .tab_more_done
    push rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.tab_hl_dim]
    mov rdx, .tab_hl_dim_len
    syscall
    pop rax
    mov byte [tmp_buf], '+'
    lea rdi, [tmp_buf + 1]
    call itoa                    ; rax = digits written
    lea rdx, [rax + 1]
    add [tab_list_cells], rdx
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [tmp_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.tab_hl_off]
    mov rdx, 4
    syscall
.tab_more_done:
    ; Back to the cursor on the prompt line, by rows. It used ESC[u,
    ; which went one row too low whenever the list scrolled the screen
    ; at the bottom. The list is a newline plus tab_list_cells cells.
    mov qword [render_pos], 0
    mov rax, [tab_list_cells]
    mov rcx, [term_width]
    cmp rcx, 1
    jbe .tab_back
    xor edx, edx
    div rcx                          ; rows the list took after its first
    test rdx, rdx
    jnz .tab_rows
    test rax, rax
    jz .tab_rows
    ; ended exactly on the right edge: onto the next row, as rb_line_end
    mov rdi, [render_pos]
    mov dword [render_buf + rdi], 0x5B1B0D20   ; ' ', CR, ESC, '['
    mov byte [render_buf + rdi + 4], 'K'
    add qword [render_pos], 5
.tab_rows:
    inc rax                          ; the newline before the list
    add [prev_cursor_row], rax
.tab_back:
    call cursor_display_width
    add rax, [prompt_visible_width]
    call rb_goto
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [render_buf]
    mov rdx, [render_pos]
    syscall

.tab_cycle_key:
    ; Read next key
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    test rax, rax
    jle .tab_cycle_cancel

    movzx eax, byte [tmp_buf]

    ; Tab = next match
    cmp al, 9
    je .tab_cycle_next

    ; Enter or Space = accept current selection
    cmp al, 10
    je .tab_cycle_accept
    cmp al, 13
    je .tab_cycle_accept
    cmp al, ' '
    je .tab_cycle_accept_space

    ; Escape = might be Shift-TAB (ESC[Z) or cancel
    cmp al, 27
    je .tab_cycle_esc

    ; Any other key = cancel and process that key
    jmp .tab_cycle_cancel_reprocess

.tab_cycle_next:
    inc r15
    cmp r15, [tab_count]
    jl .tab_cycle_erase
    xor r15d, r15d             ; wrap around
    jmp .tab_cycle_erase

.tab_cycle_prev:
    dec r15
    test r15, r15
    jns .tab_cycle_erase
    mov r15, [tab_count]
    dec r15                  ; wrap to last

.tab_cycle_erase:
    ; Restore cursor to prompt line, clear everything below
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.tab_clr_below]
    mov rdx, .tab_clr_below_len
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clr_eol_global]
    mov rdx, clr_eol_len
    syscall
    jmp .tab_cycle_redraw

.tab_cycle_esc:
    ; Check for Shift-TAB (ESC[Z) with timeout
    ; Set VMIN=0 VTIME=1 for non-blocking read (100ms timeout)
    mov byte [raw_termios + 17 + VMIN], 0
    mov byte [raw_termios + 17 + VTIME], 1
    mov rax, SYS_IOCTL
    xor edi, edi
    mov esi, TCSETSW
    lea rdx, [raw_termios]
    syscall
    ; Try to read next byte
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    ; Restore VMIN=1 VTIME=0
    mov byte [raw_termios + 17 + VMIN], 1
    mov byte [raw_termios + 17 + VTIME], 0
    push rax
    mov rax, SYS_IOCTL
    xor edi, edi
    mov esi, TCSETSW
    lea rdx, [raw_termios]
    syscall
    pop rax
    ; Check result
    test rax, rax
    jle .tab_cycle_cancel     ; timeout or error = bare ESC = cancel
    cmp byte [tmp_buf], '['
    jne .tab_cycle_cancel
    mov rax, SYS_READ
    xor edi, edi
    lea rsi, [tmp_buf]
    mov rdx, 1
    syscall
    test rax, rax
    jle .tab_cycle_cancel
    cmp byte [tmp_buf], 'Z'  ; Shift-TAB
    je .tab_cycle_prev
    jmp .tab_cycle_cancel

.tab_cycle_accept:
    ; Accept: apply the selected match permanently
    call .tab_apply_selection
    jmp .tab_cycle_cleanup

.tab_cycle_accept_space:
    ; Accept and add trailing space (or / for directories)
    call .tab_apply_selection
    ; Check d_type of selected match
    movzx eax, byte [tab_types + r15]
    cmp al, 4                ; DT_DIR
    je .tab_cycle_add_slash
    ; If d_type unknown (0) or symlink (10), stat to check
    cmp al, 10
    je .tab_cyc_stat_check
    test al, al
    jnz .tab_cycle_add_sp
.tab_cyc_stat_check:
    mov byte [line_buf + r12], 0
    sub rsp, 144
    mov rax, SYS_STAT
    lea rdi, [line_buf + r14]
    mov rsi, rsp
    syscall
    test rax, rax
    js .tab_cyc_stat_fail
    mov eax, [rsp + 24]
    and eax, 0o170000
    cmp eax, 0o040000
    je .tab_cyc_stat_dir
.tab_cyc_stat_fail:
    add rsp, 144
    jmp .tab_cycle_add_sp
.tab_cyc_stat_dir:
    add rsp, 144
.tab_cycle_add_slash:
    mov byte [line_buf + r12], '/'
    jmp .tab_cycle_sp_done
.tab_cycle_add_sp:
    mov byte [line_buf + r12], ' '
.tab_cycle_sp_done:
    inc r12
    inc qword [line_len]
    mov byte [line_buf + r12], 0  ; null-terminate
    jmp .tab_cycle_cleanup

.tab_cycle_cancel:
    ; Restore original line
    call .tab_restore_original
    jmp .tab_cycle_cleanup

.tab_cycle_cancel_reprocess:
    ; Restore original line, then re-inject the typed key (it was
    ; dropped: the loop went back to reading a new key)
    movzx eax, byte [tmp_buf]
    mov [tab_reinject], al
    call .tab_restore_original
    jmp .tab_cycle_cleanup_noread

.tab_cycle_cleanup:
.tab_cycle_cleanup_noread:
    ; Restore cursor to prompt line, clear everything below
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.tab_clr_below]
    mov rdx, .tab_clr_below_len
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [clr_eol_global]
    mov rdx, clr_eol_len
    syscall
    ; The candidate list was drawn outside the partial-redraw model;
    ; force the final redraw to take the full path so the prompt is
    ; re-emitted and the line snapshot resets cleanly.
    mov qword [needs_full_redraw], 1
    ; Redraw prompt + final line with syntax highlighting
    call full_redraw
    jmp .tab_done

.tab_up_cr: db 27, "[A", 13        ; cursor up + carriage return
.tab_cr: db 13
.tab_clr_below: db 13, 27, "[J"   ; CR + clear from cursor to end of screen
.tab_clr_below_len equ $ - .tab_clr_below

; Preview selection: save original line, replace word with selected match
.tab_preview_selection:
    ; Save original word bounds for restore
    ; (r14 = word start in line_buf, tab_word_buf = original word)
    ; Replace from r14 to current word end with selected match
    mov rsi, [tab_results + r15*8]
    mov rdi, rsi
    call strlen
    mov rcx, rax             ; match length

    ; Rebuild: line_buf[0..r14] + match + rest after original cursor
    ; Copy line prefix (before word) to suggestion_buf as temp
    lea rdi, [suggestion_buf]
    lea rsi, [line_buf]
    xor eax, eax
.tps_copy_pre:
    cmp rax, r14
    jge .tps_copy_match
    movzx edx, byte [rsi + rax]
    mov [rdi + rax], dl
    inc rax
    jmp .tps_copy_pre
.tps_copy_match:
    ; Copy match
    push rax                 ; save output position
    mov rsi, [tab_results + r15*8]
    xor ecx, ecx
.tps_cm:
    movzx edx, byte [rsi + rcx]
    test dl, dl
    jz .tps_match_done
    ; Escape spaces with backslash
    cmp dl, ' '
    jne .tps_no_esc
    mov byte [rdi + rax], '\'
    inc rax
.tps_no_esc:
    mov [rdi + rax], dl
    inc rax
    inc rcx
    jmp .tps_cm
.tps_match_done:
    mov byte [rdi + rax], 0
    mov r12, rax             ; cursor at end of replacement
    mov [line_len], rax
    ; Copy back to line_buf
    lea rsi, [suggestion_buf]
    lea rdi, [line_buf]
    xor ecx, ecx
.tps_cb:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .tps_done
    inc rcx
    jmp .tps_cb
.tps_done:
    pop rax                  ; discard
    ret

; Apply selection permanently (same as preview, already in line_buf)
.tab_apply_selection:
    call .tab_preview_selection
    ret

; Restore original line from tab_word_buf
.tab_restore_original:
    ; Rebuild: line_buf[0..r14] + tab_word_buf
    lea rdi, [line_buf]
    ; prefix is already there (line_buf[0..r14] unchanged structurally)
    lea rsi, [tab_word_buf]
    mov rax, r14
.tro_copy:
    movzx edx, byte [rsi]
    test dl, dl
    jz .tro_done
    mov [rdi + rax], dl
    inc rax
    inc rsi
    jmp .tro_copy
.tro_done:
    mov byte [rdi + rax], 0
    mov r12, rax
    mov [line_len], rax
    ret

.tab_done:
    pop r15
    pop r14
    movzx eax, byte [tab_reinject]
    test eax, eax
    jz .read_char
    mov byte [tab_reinject], 0
    mov [tmp_buf], al
    jmp .read_have_byte

.tab_no_word:
    pop r15
    pop r14
    jmp .read_char

; hist_same_as_line: rax = history index. ZF=1 if that entry is the text
; on the line. Goes by line_len: line_buf is not cut off with a 0 after a
; Backspace. Keeps rax; clobbers rcx, rdx, rsi.
hist_same_as_line:
    mov rsi, [hist_lines + rax*8]
    test rsi, rsi
    jz .hsl_differ
    mov rdx, [line_len]
    xor ecx, ecx
.hsl_loop:
    cmp rcx, rdx
    je .hsl_end
    push rax
    mov al, [rsi + rcx]
    cmp al, [line_buf + rcx]
    pop rax
    jne .hsl_ret
    inc rcx
    jmp .hsl_loop
.hsl_end:
    cmp byte [rsi + rcx], 0       ; the entry ends where the line does
.hsl_ret:
    ret
.hsl_differ:
    cmp rsp, 0                    ; ZF=0
    ret

; ── Load history line into line_buf ──────────────────────────────────
load_hist_line:
    mov rax, [hist_pos]
    mov rsi, [hist_lines + rax*8]
    test rsi, rsi
    jz .lhl_ret
    ; Copy to line_buf
    lea rdi, [line_buf]
    xor ecx, ecx
.lhl_copy:
    mov al, [rsi + rcx]
    test al, al
    jz .lhl_done
    mov [rdi + rcx], al
    inc rcx
    cmp rcx, 16382
    jge .lhl_done
    jmp .lhl_copy
.lhl_done:
    mov [rdi + rcx], byte 0
    mov [line_len], rcx
    mov r12, rcx            ; cursor at end
    call full_redraw
.lhl_ret:
    ret

; ── Redraw helpers ───────────────────────────────────────────────────
; Redraw from cursor position to end of line
redraw_from_cursor:
    push r12
    mov rcx, [line_len]
    sub rcx, r12
    jle .rfc_done
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [line_buf + r12]
    mov rdx, rcx
    syscall
    ; Move cursor back to position
    call reposition_cursor
.rfc_done:
    pop r12
    ret

; Calculate display width of line_buf[0..r12] (skipping UTF-8 continuation bytes)
; Returns display width in rax
cursor_display_width:
    push rbx
    xor eax, eax             ; display width
    xor ebx, ebx             ; byte index
.cdw_loop:
    cmp rbx, r12
    jge .cdw_done
    movzx ecx, byte [line_buf + rbx]
    inc rbx
    ; Skip continuation bytes (10xxxxxx = 0x80-0xBF)
    mov edx, ecx
    and edx, 0xC0
    cmp edx, 0x80
    je .cdw_loop              ; continuation byte, don't count
    inc eax                   ; leading byte or ASCII, count as 1 column
    jmp .cdw_loop
.cdw_done:
    pop rbx
    ret

; Reposition cursor (move to start of input, then forward r12 positions)
reposition_cursor:
    push r12
    ; Carriage return
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.cr]
    mov rdx, 1
    syscall
    ; Move forward past prompt (dynamic width)
    ; Use absolute column positioning
    mov rax, r12
    add rax, [prompt_visible_width]
    ; Write ESC[{n}G to set cursor column
    lea rdi, [tmp_buf]
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    add rax, 1              ; 1-indexed
    push rdi
    lea rdi, [tmp_buf + 2]
    call itoa
    pop rdi
    add rdi, rax
    add rdi, 2
    mov byte [rdi], 'G'
    inc rdi
    ; Write
    mov rax, SYS_WRITE
    mov rdx, rdi
    lea rsi, [tmp_buf]
    sub rdx, rsi
    mov rdi, 1
    syscall
    pop r12
    ret
.cr: db 13

; ── Relative cursor moves for the line editor ─────────────────────────
; The editor used to save the cursor at the end of the prompt (ESC[s)
; and return there (ESC[u) on every key. ESC[u goes to a fixed screen
; row, so once a long line scrolled the screen at the bottom, every
; redraw landed on the wrong row. Now prev_cursor_row holds the rows
; between the prompt's row and the cursor, and moves are relative
; (ESC[nA / ESC[nB), which scrolling does not disturb. Positions are
; counted in cells from the prompt's first cell. All of these append
; to render_buf.

; rb_put_csi — ESC[<rax><dl>
rb_put_csi:
    push rbx
    movzx ebx, dl
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi + 2]
    mov byte [rdi - 2], 27
    mov byte [rdi - 1], '['
    call itoa                        ; rax = digits written at rdi
    add rdi, rax
    mov [rdi], bl
    inc rdi
    lea rax, [render_buf]
    sub rdi, rax
    mov [render_pos], rdi
    pop rbx
    ret

; rb_move_row — rax = target row. Up or down from prev_cursor_row.
rb_move_row:
    push rbx
    mov rbx, rax
    sub rax, [prev_cursor_row]
    jz .rmr_done
    mov dl, 'B'
    jg .rmr_emit
    neg rax
    mov dl, 'A'
.rmr_emit:
    call rb_put_csi
.rmr_done:
    mov [prev_cursor_row], rbx
    pop rbx
    ret

; rb_col — rax = column. CR, then ESC[<col+1>G unless it is column 0.
rb_col:
    mov rdi, [render_pos]
    mov byte [render_buf + rdi], 13
    inc qword [render_pos]
    test rax, rax
    jz .rc_done
    inc rax
    mov dl, 'G'
    jmp rb_put_csi
.rc_done:
    ret

; rb_goto — rax = cell position. Moves the cursor there.
rb_goto:
    mov rcx, [term_width]
    cmp rcx, 1
    jbe .rg_flat
    xor edx, edx
    div rcx                          ; rax = row, rdx = column
    push rdx
    call rb_move_row
    pop rax
    jmp rb_col
.rg_flat:
    push rax
    xor eax, eax
    call rb_move_row
    pop rax
    jmp rb_col

; rb_line_end — call right after writing the line up to its end; records
; the cursor's row. A line that ends exactly at the right edge leaves the
; cursor "waiting to wrap", which terminals handle differently: a space
; and CR put it at the start of the next row in all of them, and ESC[K
; erases the space.
rb_line_end:
    push r12
    mov r12, [line_len]
    call cursor_display_width
    pop r12
    add rax, [prompt_visible_width]
    mov rcx, [term_width]
    cmp rcx, 1
    jbe .rle_flat
    xor edx, edx
    div rcx
    mov [prev_cursor_row], rax
    test rdx, rdx
    jnz .rle_done
    test rax, rax
    jz .rle_done                     ; nothing written at all
    mov rdi, [render_pos]
    mov dword [render_buf + rdi], 0x5B1B0D20   ; ' ', CR, ESC, '['
    mov byte [render_buf + rdi + 4], 'K'
    add qword [render_pos], 5
.rle_done:
    ret
.rle_flat:
    mov qword [prev_cursor_row], 0
    ret

; Full redraw: CR, clear line, print prompt, print line
; All output batched into render_buf for single write (no flicker)
; ──────────────────────────────────────────────────────────────────────
; full_redraw — router. On most keystrokes (insert/delete/move) we can
; skip re-printing the prompt and re-outputting unchanged bytes of the
; line; that's the partial path, which slashes per-keystroke output
; from ~150-500 bytes to ~10-50 bytes (issue isene/bare#5). The slow
; path is the original do_full_redraw, used on first render, after
; tab-completion, after Ctrl-L, after SIGWINCH, etc.
; ──────────────────────────────────────────────────────────────────────
full_redraw:
    cmp qword [needs_full_redraw], 0
    jne .fr_force_full
    call do_partial_redraw
    test rax, rax
    jz .fr_snapshot
.fr_force_full:
    call do_full_redraw
    mov qword [needs_full_redraw], 0
.fr_snapshot:
    ; Snapshot line_buf → prev_line_buf so the next call can compute
    ; first-diff cheaply. Copy at most line_len bytes; prev_line_len
    ; tracks how much is valid.
    mov rcx, [line_len]
    mov [prev_line_len], rcx
    test rcx, rcx
    jz .fr_done
    lea rsi, [line_buf]
    lea rdi, [prev_line_buf]
.fr_copy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .fr_copy
.fr_done:
    ret

; ──────────────────────────────────────────────────────────────────────
; do_partial_redraw — attempts a minimal redraw based on diff vs.
; prev_line_buf. Returns rax = 0 on success, rax = 1 on "couldn't do
; it, please call do_full_redraw instead".
;
; Algorithm:
;   1. Find first byte where line_buf and prev_line_buf differ.
;   2. If diff is at offset 0 → give up (no partial win, fall through).
;   3. Compute visual column of that byte via cursor_display_width.
;   4. Re-highlight the whole line into suggestion_buf (so colors
;      that propagate past the edit point get refreshed).
;   5. Walk suggestion_buf skipping ANSI escapes, count printable
;      cells until we reach the first-diff column. Record byte offset.
;   6. Emit:  ESC[u                       (restore to end-of-prompt)
;             cursor-down N rows + abs col M   (to first-diff cell)
;             suggestion_buf[byte_off..]  (tail of new render)
;             ESC[J                       (clear remainder of screen)
;             cursor reposition           (same logic as full path)
;      in one SYS_WRITE.
;
; The prompt is not re-printed. The unchanged prefix of the line is
; not re-output. ESC[J handles shrinks that drop a wrapped row.
; ──────────────────────────────────────────────────────────────────────
do_partial_redraw:
    push r12
    push r13
    push r14
    push rbx

    ; --- 1. Find first_diff_byte ---
    mov rbx, [line_len]
    mov rcx, [prev_line_len]
    cmp rbx, rcx
    jle .dpr_min_ok
    mov rbx, rcx
.dpr_min_ok:
    ; rbx = min(line_len, prev_line_len). Scan for first byte difference.
    xor ecx, ecx
.dpr_scan:
    cmp rcx, rbx
    jge .dpr_scan_done
    mov al, [line_buf + rcx]
    cmp al, [prev_line_buf + rcx]
    jne .dpr_scan_done
    inc rcx
    jmp .dpr_scan
.dpr_scan_done:
    ; rcx = first_diff_byte (or min length if no diff in common prefix).
    ; If the lines are identical entirely, no buffer change — just
    ; reposition the cursor; the user moved it with arrow keys etc.
    cmp rcx, [line_len]
    jne .dpr_have_diff
    cmp rcx, [prev_line_len]
    jne .dpr_have_diff
    ; No buffer change at all. Skip straight to cursor reposition.
    mov qword [pr_first_diff], 0
    mov qword [pr_first_diff_col], 0
    mov qword [pr_output_len], 0
    mov qword [pr_byte_off], 0
    jmp .dpr_just_reposition
.dpr_have_diff:
    ; If diff is at offset 0, partial buys us nothing (would have to
    ; re-output the whole line anyway and we lose the prompt-skip win
    ; if first_diff_col is 0). Fall back to full redraw.
    test rcx, rcx
    jnz .dpr_have_nonzero_diff
    mov rax, 1
    pop rbx
    pop r14
    pop r13
    pop r12
    ret
.dpr_have_nonzero_diff:
    ; Conservative gate: partial-redraw is only safe when the COMMAND
    ; word (the bytes up to the first space) is unchanged, because the
    ; highlighter colours the command word differently from arguments,
    ; and a one-character change there reflows the colouring of the
    ; entire word. Two cases to fall back to full redraw on:
    ;   (a) line_buf has no space yet — every keystroke is editing the
    ;       command word, so we cannot reuse the previously-emitted
    ;       command-word bytes.
    ;   (b) first_diff_byte is <= first_space_byte — the change touches
    ;       the command word.
    push rcx                              ; save first_diff_byte
    xor edx, edx
.dpr_find_space:
    cmp rdx, [line_len]
    jge .dpr_no_space
    cmp byte [line_buf + rdx], ' '
    je .dpr_have_space
    inc rdx
    jmp .dpr_find_space
.dpr_no_space:
    pop rcx
    mov rax, 1                            ; fall back to full redraw
    pop rbx
    pop r14
    pop r13
    pop r12
    ret
.dpr_have_space:
    pop rcx                               ; restore first_diff_byte
    cmp rcx, rdx
    jg .dpr_partial_safe                  ; first_diff strictly past first space → safe
    mov rax, 1                            ; touches command word → full
    pop rbx
    pop r14
    pop r13
    pop r12
    ret
.dpr_partial_safe:
    mov [pr_first_diff], rcx

    ; --- 2. Visual column of first_diff_byte ---
    push r12
    mov r12, rcx
    call cursor_display_width
    pop r12
    mov [pr_first_diff_col], rax

    ; --- 3. Re-highlight (or copy plain) into suggestion_buf ---
    cmp qword [is_tty], 0
    je .dpr_plain
    ; render_to_buf = 1: syntax_highlight_line fills suggestion_buf and
    ; writes nothing. With 0 it also wrote the whole line to the
    ; terminal on every key (ESC[J erased it), so typing a 5000-char
    ; line sent about 12 MB.
    mov qword [render_to_buf], 1
    call syntax_highlight_line
    mov qword [render_to_buf], 0
    mov rax, [shl_output_len]
    mov [pr_output_len], rax
    jmp .dpr_have_output
.dpr_plain:
    mov rcx, [line_len]
    mov [pr_output_len], rcx
    test rcx, rcx
    jz .dpr_have_output
    lea rsi, [line_buf]
    lea rdi, [suggestion_buf]
.dpr_copy_plain:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .dpr_copy_plain
.dpr_have_output:

    ; --- 4. Walk suggestion_buf, find byte offset for first_diff_col ---
    mov r13, [pr_first_diff_col]   ; target column count
    xor r14d, r14d                 ; byte position in suggestion_buf
    xor ebx, ebx                   ; printable cells seen
    mov rcx, [pr_output_len]
.dpr_walk:
    cmp r14, rcx
    jge .dpr_walk_done
    cmp rbx, r13
    jge .dpr_walk_done
    mov al, [suggestion_buf + r14]
    cmp al, 0x1b                   ; ESC
    je .dpr_walk_esc
    ; UTF-8 continuation byte? (10xxxxxx)
    mov dl, al
    and dl, 0xC0
    cmp dl, 0x80
    je .dpr_walk_cont
    ; Leading or ASCII byte — counts as one visible cell.
    inc rbx
.dpr_walk_cont:
    inc r14
    jmp .dpr_walk
.dpr_walk_esc:
    ; Skip ESC [ ... <final byte 0x40..0x7E>
    inc r14
    cmp r14, rcx
    jge .dpr_walk_done
    cmp byte [suggestion_buf + r14], '['
    jne .dpr_walk                  ; bare ESC, skip just it
    inc r14
.dpr_walk_csi:
    cmp r14, rcx
    jge .dpr_walk_done
    mov al, [suggestion_buf + r14]
    inc r14
    cmp al, 0x40
    jl .dpr_walk_csi
    cmp al, 0x7E
    jg .dpr_walk_csi
    jmp .dpr_walk
.dpr_walk_done:
    mov [pr_byte_off], r14

    ; --- 5. Build the render_buf and emit it ---
.dpr_just_reposition:
    mov qword [render_pos], 0

    ; If there's no buffer change at all (pure cursor reposition),
    ; skip the line-content emit and just reposition.
    cmp qword [pr_output_len], 0
    jne .dpr_emit_line
    cmp qword [pr_first_diff_col], 0
    jne .dpr_emit_line
    cmp qword [pr_first_diff], 0
    je .dpr_skip_to_repos

.dpr_emit_line:
    ; (b) Move the cursor to the first changed cell.
    mov rax, [pr_first_diff_col]
    add rax, [prompt_visible_width]
    call rb_goto
    cmp qword [term_width], 1
    ja .dpr_emit_content             ; as before, only a width-less
                                     ; terminal replays the colours
    ; (c.0) Replay ANSI prefix. The cursor is now at the first-diff
    ; cell, but the terminal's SGR state is whatever the previous frame
    ; left behind. The suggestion_buf bytes from 0..byte_off may
    ; contain ESC sequences that set the SGR state that should be live
    ; at byte_off (e.g. "command word in cyan" set at col 0 carries
    ; through to col first_diff_col when both are in the same word).
    ; Reset, then re-emit every ESC sequence in suggestion_buf[0..off]
    ; so the resumed output picks up the correct colours.
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi]
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    mov byte [rdi+2], '0'
    mov byte [rdi+3], 'm'
    add qword [render_pos], 4
    cmp qword [pr_byte_off], 0
    je .dpr_emit_content
    xor r14d, r14d                       ; scan position in suggestion_buf
    mov r13, [pr_byte_off]
.dpr_replay:
    cmp r14, r13
    jge .dpr_emit_content
    mov al, [suggestion_buf + r14]
    cmp al, 0x1b
    jne .dpr_replay_skip_text
    ; Found ESC. Locate the sequence end and copy the run into
    ; render_buf, then continue past it. Format: ESC [ ... <final>
    ; where final is 0x40..0x7E.
    mov rcx, r14                         ; start of sequence
    inc r14
    cmp r14, r13
    jge .dpr_replay_copy
    cmp byte [suggestion_buf + r14], '['
    jne .dpr_replay_copy_bare_esc        ; bare ESC (rare), copy just it
    inc r14
.dpr_replay_csi:
    cmp r14, r13
    jge .dpr_replay_copy
    mov dl, [suggestion_buf + r14]
    inc r14
    cmp dl, 0x40
    jl .dpr_replay_csi
    cmp dl, 0x7E
    jg .dpr_replay_csi
    ; r14 now points one past the final byte. Copy [rcx..r14) to render_buf.
.dpr_replay_copy:
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi]
    mov rsi, rcx
    lea rsi, [suggestion_buf + rsi]
    mov r8, r14
    sub r8, rcx                          ; bytes to copy
.dpr_replay_cpy:
    test r8, r8
    jz .dpr_replay_cpy_done
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec r8
    jmp .dpr_replay_cpy
.dpr_replay_cpy_done:
    mov rax, rdi
    lea rdi, [render_buf]
    sub rax, rdi
    mov [render_pos], rax
    jmp .dpr_replay
.dpr_replay_copy_bare_esc:
    ; bare ESC alone — copy 1 byte
    mov rdi, [render_pos]
    mov byte [render_buf + rdi], 0x1b
    inc qword [render_pos]
    jmp .dpr_replay
.dpr_replay_skip_text:
    inc r14
    jmp .dpr_replay

.dpr_emit_content:
    ; (c) Copy suggestion_buf[byte_off .. output_len] into render_buf.
    mov rcx, [pr_output_len]
    sub rcx, [pr_byte_off]
    jbe .dpr_after_content
    mov rsi, [pr_byte_off]
    lea rsi, [suggestion_buf + rsi]
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi]
.dpr_emit_cpy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .dpr_emit_cpy
    mov rax, rdi
    lea rdi, [render_buf]
    sub rax, rdi
    mov [render_pos], rax

.dpr_after_content:
    call rb_line_end
    ; (d) ESC[J — clear from cursor to end of screen (handles wrap shrinks)
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi]
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    mov byte [rdi+2], 'J'
    add qword [render_pos], 3

.dpr_skip_to_repos:
    ; (e) Move to the cursor position (r12 = byte pos).
    call cursor_display_width
    add rax, [prompt_visible_width]
    call rb_goto

.dpr_emit_write:
    ; --- 6. Single SYS_WRITE of the whole batch ---
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [render_buf]
    mov rdx, [render_pos]
    syscall

    xor eax, eax                   ; success
    pop rbx
    pop r14
    pop r13
    pop r12
    ret

; ──────────────────────────────────────────────────────────────────────
; do_full_redraw — the original full redraw, kept verbatim. Called
; from full_redraw via the router above when needs_full_redraw is set
; or when do_partial_redraw declined.
; ──────────────────────────────────────────────────────────────────────
do_full_redraw:
    push r12
    push rbx

    ; Initialize render buffer
    mov qword [render_pos], 0

    ; 1. Back to column 0 of the prompt's row, then RE-PRINT the prompt
    ; (same cells, same bytes; recovers from anything that overwrote the
    ; prompt area, e.g. tab-completion output or a child's output that
    ; did not end in a newline). Then ESC[J clears from the prompt down.
    xor eax, eax
    call rb_move_row
    xor eax, eax
    call rb_col

    ; Set batching flag for all sub-calls
    mov qword [render_to_buf], 1

    ; 2. Re-print prompt
    call print_prompt

    ; 3. ESC[J after the prompt to clear from end-of-prompt down
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi]
    mov byte [rdi+0], 27
    mov byte [rdi+1], '['
    mov byte [rdi+2], 'J'
    add rdi, 3
    lea rax, [render_buf]
    sub rdi, rax
    mov [render_pos], rdi

    ; 4. Syntax highlighted line content
    mov rcx, [line_len]
    test rcx, rcx
    jz .fd_repos
    cmp qword [is_tty], 0
    je .fd_plain_buf
    ; syntax_highlight_line writes to suggestion_buf (skips write when render_to_buf=1)
    call syntax_highlight_line
    ; Copy suggestion_buf output into render_buf
    mov rcx, [shl_output_len]
    test rcx, rcx
    jz .fd_repos
    lea rsi, [suggestion_buf]
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi]
    xor eax, eax
.fd_copy_hl:
    cmp rax, rcx
    jge .fd_copy_done
    movzx edx, byte [rsi + rax]
    mov [rdi + rax], dl
    inc rax
    jmp .fd_copy_hl
.fd_copy_done:
    add [render_pos], rcx
    jmp .fd_repos

.fd_plain_buf:
    ; Copy plain line_buf into render_buf
    mov rcx, [line_len]
    lea rsi, [line_buf]
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi]
    xor eax, eax
.fd_plain_copy:
    cmp rax, rcx
    jge .fd_plain_done
    movzx edx, byte [rsi + rax]
    mov [rdi + rax], dl
    inc rax
    jmp .fd_plain_copy
.fd_plain_done:
    add [render_pos], rcx

.fd_repos:
    ; Record where the line ended, then move to the cursor position.
    call rb_line_end
    call cursor_display_width   ; rax = display width of line_buf[0..r12]
    add rax, [prompt_visible_width]
    call rb_goto

.fd_repos_done:

    ; 5. Clear batching flag and single write of entire render buffer
    mov qword [render_to_buf], 0
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [render_buf]
    mov rdx, [render_pos]
    syscall

    pop rbx
    pop r12
    ret

; ══════════════════════════════════════════════════════════════════════
; expand_line — expands ~, $VAR, ${VAR}, $? and $$ in line_buf (through
; expand_buf). It reads quotes as the parser will: nothing expands in
; '...'; in "..." variables do; a backslash keeps the next character, so
; \$HOME stays $HOME. Values go in through put_escaped. ~ expands at the
; start of a word, or after = or : in an assignment (PATH=~/a:~/b), not
; inside host:~/x. HOME comes from the live environment, so export
; HOME=... counts.
; ══════════════════════════════════════════════════════════════════════
expand_line:
    push rbx
    push r12
    push r13
    push r14
    push r15
    lea rsi, [line_buf]
    lea rdi, [expand_buf]
    xor r12d, r12d                 ; output position
    mov r14, EXPAND_MAX
    xor ebx, ebx                   ; bl = 1 inside "..."
    mov [exp_word_start], rsi
.exp_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .exp_done
    cmp al, '\'
    je .exp_backslash
    cmp al, '"'
    je .exp_dquote
    cmp al, '$'
    je .exp_dollar
    test bl, bl
    jnz .exp_copy_char             ; inside "...": only $ and \ act
    cmp al, 0x27
    je .exp_single_quote
    cmp al, ' '
    je .exp_blank
    cmp al, 9
    je .exp_blank
    cmp al, '~'
    je .exp_tilde
    jmp .exp_copy_char

.exp_blank:
    cmp r12, r14
    jae .exp_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    mov [exp_word_start], rsi
    jmp .exp_loop

.exp_dquote:
    xor bl, 1
    jmp .exp_copy_char

.exp_backslash:                    ; keep \ and the next char as they are
    cmp r12, r14
    jae .exp_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    movzx eax, byte [rsi]
    test al, al
    jz .exp_done
    jmp .exp_copy_char

.exp_single_quote:
    cmp r12, r14
    jae .exp_done
    mov [rdi + r12], al
    inc r12
    inc rsi
.exp_sq_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .exp_done
    cmp r12, r14
    jae .exp_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    cmp al, 0x27
    je .exp_loop
    jmp .exp_sq_loop

.exp_tilde:
    cmp rsi, [exp_word_start]
    je .exp_tilde_next
    movzx eax, byte [rsi - 1]
    cmp al, '='
    je .exp_tilde_assign
    cmp al, ':'
    jne .exp_tilde_literal
.exp_tilde_assign:                 ; only in a word with an = before it
    mov rcx, [exp_word_start]
.exp_ta_scan:
    cmp rcx, rsi
    jae .exp_tilde_literal
    cmp byte [rcx], '='
    je .exp_tilde_next
    inc rcx
    jmp .exp_ta_scan
.exp_tilde_next:
    movzx eax, byte [rsi + 1]
    test al, al
    jz .exp_tilde_expand
    cmp al, '/'
    je .exp_tilde_expand
    cmp al, ' '
    je .exp_tilde_expand
    cmp al, 9
    je .exp_tilde_expand
    cmp al, ':'
    je .exp_tilde_expand
.exp_tilde_literal:
    movzx eax, byte [rsi]
    jmp .exp_copy_char
.exp_tilde_expand:
    push rsi
    push rdi
    lea rdi, [exp_home_name]
    call lookup_env_var
    pop rdi
    pop rsi
    test rax, rax
    jz .exp_tilde_literal
    mov rcx, rax
    mov byte [esc_mode], 2
    call put_escaped
    inc rsi
    jmp .exp_loop

.exp_dollar:
    movzx ecx, byte [rsi + 1]
    cmp cl, '?'
    je .exp_status
    cmp cl, '$'
    je .exp_pid
    cmp cl, '{'
    je .exp_brace
    mov eax, ecx
    call is_var_char
    test al, al
    jnz .exp_var
.exp_dollar_literal:
    movzx eax, byte [rsi]          ; a $ that starts nothing stays
    jmp .exp_copy_char

.exp_status:
    mov rax, [last_status]
    jmp .exp_number
.exp_pid:
    mov rax, [my_pid]
.exp_number:
    add rsi, 2
    push rsi
    push rdi
    lea rdi, [num_buf]
    call itoa
    mov byte [num_buf + rax], 0
    pop rdi
    pop rsi
    lea rcx, [num_buf]
    call .exp_put
    jmp .exp_loop

.exp_brace:                        ; ${VAR}
    lea r13, [rsi + 2]
    mov rcx, r13
.exp_br_scan:
    cmp byte [rcx], 0
    je .exp_dollar_literal         ; no closing }: text
    cmp byte [rcx], '}'
    je .exp_br_found
    inc rcx
    jmp .exp_br_scan
.exp_br_found:
    mov byte [rcx], 0
    push rcx
    push rsi
    push rdi
    mov rdi, r13
    call lookup_env_var
    pop rdi
    pop rsi
    pop rcx
    mov byte [rcx], '}'
    lea rsi, [rcx + 1]
    test rax, rax
    jz .exp_loop                   ; unset: nothing
    mov rcx, rax
    call .exp_put
    jmp .exp_loop

.exp_var:                          ; $VAR
    lea r13, [rsi + 1]
    mov rcx, r13
.exp_vs:
    movzx eax, byte [rcx]
    call is_var_char
    test al, al
    jz .exp_ve
    inc rcx
    jmp .exp_vs
.exp_ve:
    movzx r15d, byte [rcx]
    mov byte [rcx], 0
    push rcx
    push rsi
    push rdi
    mov rdi, r13
    call lookup_env_var
    pop rdi
    pop rsi
    pop rcx
    mov [rcx], r15b
    mov rsi, rcx
    test rax, rax
    jz .exp_loop
    mov rcx, rax
    call .exp_put
    jmp .exp_loop

.exp_put:                          ; value in rcx, quoted the way bl says
    mov [esc_mode], bl
    jmp put_escaped

.exp_copy_char:
    cmp r12, r14
    jae .exp_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    jmp .exp_loop

.exp_done:
    mov byte [rdi + r12], 0
    lea rsi, [expand_buf]
    lea rdi, [line_buf]
    call strcpy_rsi_rdi
    mov [line_len], rax
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Check if al is a valid variable name character (a-z, A-Z, 0-9, _)
; Input: eax = character
; Output: al = 1 if valid, 0 if not
; Clobbers only eax
is_var_char:
    cmp al, '_'
    je .ivc_yes
    cmp al, 'a'
    jl .ivc_check_upper
    cmp al, 'z'
    jle .ivc_yes
.ivc_check_upper:
    cmp al, 'A'
    jl .ivc_check_digit
    cmp al, 'Z'
    jle .ivc_yes
.ivc_check_digit:
    cmp al, '0'
    jl .ivc_no
    cmp al, '9'
    jle .ivc_yes
.ivc_no:
    xor eax, eax
    ret
.ivc_yes:
    mov eax, 1
    ret

; Look up a variable name in the environment
; rdi = pointer to null-terminated variable name
; Returns: rax = pointer to value (after =), or 0 if not found
lookup_env_var:
    push rbx
    push r12
    push r13
    mov r12, rdi            ; save var name

    ; First search env_array (custom env)
    xor ecx, ecx
.lev_loop:
    cmp rcx, [env_count]
    jge .lev_notfound
    mov rsi, [env_array + rcx*8]
    test rsi, rsi
    jz .lev_next
    ; Compare var name against beginning of this entry
    mov rdi, r12
    mov rbx, rsi
.lev_cmp:
    movzx eax, byte [rdi]
    test al, al
    jz .lev_check_eq
    movzx edx, byte [rbx]
    cmp al, dl
    jne .lev_next
    inc rdi
    inc rbx
    jmp .lev_cmp
.lev_check_eq:
    cmp byte [rbx], '='
    jne .lev_next
    ; Found it
    lea rax, [rbx + 1]
    pop r13
    pop r12
    pop rbx
    ret
.lev_next:
    inc rcx
    jmp .lev_loop

    ; env_array is initialized from envp, so no fallback needed.
    ; This ensures unset works correctly.

.lev_notfound:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Command chaining: split by ;, &&, || and execute sequentially
; rdi = pointer to null-terminated line
; ══════════════════════════════════════════════════════════════════════
execute_chained_line:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    mov rbp, rsp

    ; Work on a private copy on the stack. Each command is expanded into
    ; line_buf just before it runs (expand_segment), so the split must
    ; not point into line_buf; the copy also keeps a nick's nested chain
    ; from overwriting this one.
    push rdi
    call strlen
    pop rsi
    lea rcx, [rax + 16]
    and rcx, -16
    sub rsp, rcx
    mov rdi, rsp
    call strcpy_rsi_rdi
    mov r15, rsp             ; save line pointer

    ; Parse the line into chain_cmds[] and chain_ops[]
    call parse_chain

    ; Execute each command in sequence
    xor r12d, r12d             ; chain index
.chain_loop:
    cmp r12, [chain_count]
    jge .chain_done

    ; Check the operator before this command (if not first)
    test r12, r12
    jz .chain_exec           ; first command always runs

    ; Get the operator before this command
    movzx eax, byte [chain_ops + r12 - 1]
    cmp al, 2                ; &&
    je .chain_check_and
    cmp al, 3                ; ||
    je .chain_check_or
    ; Operator is ; (1) or none (0): always execute
    jmp .chain_exec

.chain_check_and:
    ; Only execute if last_status == 0
    cmp qword [last_status], 0
    jne .chain_skip
    jmp .chain_exec

.chain_check_or:
    ; Only execute if last_status != 0
    cmp qword [last_status], 0
    je .chain_skip
    jmp .chain_exec

.chain_skip:
    inc r12
    jmp .chain_loop

.chain_exec:
    ; Get command pointer
    mov rdi, [chain_cmds + r12*8]
    ; Skip leading spaces
    mov rsi, rdi
    call skip_spaces
    mov rdi, rsi
    ; Check if empty
    cmp byte [rdi], 0
    je .chain_next

    ; Expand this command now, not the whole line up front: `false; echo
    ; $?` printed 0, `export X=1; echo $X` printed nothing, and a ; or &&
    ; in $(...) output started a second command.
    call expand_segment      ; rdi = line_buf

    ; Check for background execution (&)
    push rdi
    call check_background
    pop rdi
    ; rax = 1 if background, 0 if not

    test rax, rax
    jnz .chain_exec_bg

    ; Normal execution (may contain pipes)
    call execute_line
    jmp .chain_next

.chain_exec_bg:
    ; Background execution
    call execute_line_bg
    jmp .chain_next

.chain_next:
    cmp byte [chain_abort], 0      ; Ctrl-C killed a command: the rest of
    jne .chain_done                ; the line does not run
    inc r12
    jmp .chain_loop

.chain_done:
    mov rsp, rbp
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; decode_wait_status — eax = raw wait4 status of a child that ended.
; Returns eax = the shell status: the exit code, or 128 + the signal when
; a signal killed it. Reading only the exit byte made a Ctrl-C'd command
; count as success, so `make && make install` went on to install. A
; Ctrl-C death also sets chain_abort, which stops the rest of the line.
; Clobbers ecx.
decode_wait_status:
    mov ecx, eax
    and ecx, 0x7f
    jz .dws_exited
    cmp ecx, 2                     ; SIGINT
    jne .dws_signal
    mov byte [chain_abort], 1
.dws_signal:
    lea eax, [ecx + 128]
    ret
.dws_exited:
    shr eax, 8
    and eax, 0xff
    ret

; expand_segment — rdi = one command of a chain. Copies it into line_buf
; and runs the expansions on it: $(...), ~ and $VAR, {a,b}, gnicks.
; Returns rdi = line_buf.
expand_segment:
    mov rsi, rdi
    lea rdi, [line_buf]
    call strcpy_rsi_rdi
    mov [line_len], rax
    call expand_cmd_subst
    call expand_line
    call expand_braces
    call expand_gnicks
    lea rdi, [line_buf]
    ret

; Parse line into chain commands and operators
; r15 = line pointer
parse_chain:
    push rbx
    push r12

    mov rsi, r15
    xor ecx, ecx            ; command count
    mov [chain_cmds], rsi    ; first command starts at beginning

    ; Skip chain splitting for alias definitions (value may contain ;)
    cmp byte [rsi], ':'
    jne .pc_scan
    ; Check for :nick, :gnick, :abbrev
    push rsi
    inc rsi                  ; skip ':'
    lea rdi, [.pc_str_nick]
    call .pc_prefix_check
    test rax, rax
    jnz .pc_no_split
    lea rdi, [.pc_str_gnick]
    call .pc_prefix_check
    test rax, rax
    jnz .pc_no_split
    lea rdi, [.pc_str_abbrev]
    call .pc_prefix_check
    test rax, rax
    jnz .pc_no_split
    pop rsi
    jmp .pc_scan

.pc_no_split:
    pop rsi
    ; Treat entire line as one command
    mov qword [chain_count], 1
    pop r12
    pop rbx
    ret

.pc_prefix_check:
    ; rsi = source (after ':'), rdi = target string
    ; Returns rax=1 if prefix matches followed by space/null, rax=0 otherwise
    push rsi
.pc_pc_loop:
    movzx eax, byte [rdi]
    test al, al
    jz .pc_pc_end
    movzx ebx, byte [rsi]
    cmp al, bl
    jne .pc_pc_fail
    inc rsi
    inc rdi
    jmp .pc_pc_loop
.pc_pc_end:
    ; Check that next char is space or null (word boundary)
    movzx eax, byte [rsi]
    cmp al, ' '
    je .pc_pc_yes
    test al, al
    jz .pc_pc_yes
.pc_pc_fail:
    pop rsi
    xor eax, eax
    ret
.pc_pc_yes:
    pop rsi
    mov eax, 1
    ret

.pc_str_nick: db "nick", 0
.pc_str_gnick: db "gnick", 0
.pc_str_abbrev: db "abbrev", 0

.pc_scan:
    movzx eax, byte [rsi]
    test al, al
    jz .pc_end_cmd

    ; Check for single quotes (skip contents)
    cmp al, 0x27
    je .pc_skip_squote
    ; Check for double quotes (skip contents)
    cmp al, '"'
    je .pc_skip_dquote
    ; A backslash hides the next character: `echo a\;b` is one command.
    cmp al, '\'
    je .pc_skip_escape
    ; The line is split BEFORE it is expanded, so the text of $(...)
    ; and `...` is still here raw: a ; inside it must not split the line.
    cmp al, '`'
    je .pc_skip_bquote
    cmp al, '$'
    jne .pc_not_subst
    cmp byte [rsi + 1], '('
    je .pc_skip_subst
.pc_not_subst:
    ; chain_cmds holds MAX_CHAIN: past that, stop splitting (it had no
    ; limit, and 73 commands crashed the shell).
    cmp ecx, MAX_CHAIN - 2
    ja .pc_advance

    ; Check for || (must check before single |)
    cmp al, '|'
    jne .pc_check_amp
    cmp byte [rsi + 1], '|'
    jne .pc_check_pipe
    ; Found ||
    mov byte [rsi], 0       ; null-terminate previous command
    mov [chain_ops + rcx], byte 3  ; ||
    inc ecx
    add rsi, 2              ; skip ||
    ; Skip spaces
.pc_skip_sp1:
    cmp byte [rsi], ' '
    jne .pc_store1
    inc rsi
    jmp .pc_skip_sp1
.pc_store1:
    mov [chain_cmds + rcx*8], rsi
    jmp .pc_scan

.pc_check_pipe:
    ; Single | is NOT a chain operator, it's a pipe
    ; Let execute_line handle it
    inc rsi
    jmp .pc_scan

.pc_check_amp:
    cmp al, '&'
    jne .pc_check_semi
    cmp byte [rsi + 1], '&'
    jne .pc_not_chain_amp
    ; Found &&
    mov byte [rsi], 0
    mov [chain_ops + rcx], byte 2  ; &&
    inc ecx
    add rsi, 2
.pc_skip_sp2:
    cmp byte [rsi], ' '
    jne .pc_store2
    inc rsi
    jmp .pc_skip_sp2
.pc_store2:
    mov [chain_cmds + rcx*8], rsi
    jmp .pc_scan

.pc_not_chain_amp:
    ; Single & is background operator, don't split here
    inc rsi
    jmp .pc_scan

.pc_check_semi:
    cmp al, ';'
    jne .pc_advance
    ; Found ;
    mov byte [rsi], 0
    mov [chain_ops + rcx], byte 1  ; ;
    inc ecx
    inc rsi
.pc_skip_sp3:
    cmp byte [rsi], ' '
    jne .pc_store3
    inc rsi
    jmp .pc_skip_sp3
.pc_store3:
    mov [chain_cmds + rcx*8], rsi
    jmp .pc_scan

.pc_advance:
    inc rsi
    jmp .pc_scan

.pc_skip_squote:
    inc rsi
.pc_sq_loop:
    cmp byte [rsi], 0
    je .pc_end_cmd
    cmp byte [rsi], 0x27
    je .pc_sq_done
    inc rsi
    jmp .pc_sq_loop
.pc_sq_done:
    inc rsi
    jmp .pc_scan

.pc_skip_dquote:
    inc rsi
.pc_dq_loop:
    cmp byte [rsi], 0
    je .pc_end_cmd
    cmp byte [rsi], '"'
    je .pc_dq_done
    inc rsi
    jmp .pc_dq_loop
.pc_dq_done:
    inc rsi
    jmp .pc_scan

.pc_skip_escape:
    inc rsi
    cmp byte [rsi], 0
    je .pc_end_cmd
    inc rsi
    jmp .pc_scan

.pc_skip_bquote:
    inc rsi
.pc_bq_loop:
    cmp byte [rsi], 0
    je .pc_end_cmd
    cmp byte [rsi], '`'
    je .pc_dq_done                 ; step past the closing ` and go on
    inc rsi
    jmp .pc_bq_loop

.pc_skip_subst:
    add rsi, 2                     ; past "$("
    mov edx, 1                     ; paren depth
.pc_ss_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .pc_end_cmd
    cmp al, 0x27                   ; quoted text inside: skip whole
    je .pc_ss_squote
    cmp al, '('
    jne .pc_ss_close
    inc edx
    jmp .pc_ss_next
.pc_ss_close:
    cmp al, ')'
    jne .pc_ss_next
    dec edx
    jz .pc_dq_done                 ; step past the closing ) and go on
.pc_ss_next:
    inc rsi
    jmp .pc_ss_loop
.pc_ss_squote:
    inc rsi
.pc_ss_sq:
    cmp byte [rsi], 0
    je .pc_end_cmd
    cmp byte [rsi], 0x27
    je .pc_ss_next
    inc rsi
    jmp .pc_ss_sq

.pc_end_cmd:
    inc ecx
    mov [chain_count], rcx

    pop r12
    pop rbx
    ret

; Check if line ends with & (background execution)
; rdi = command string
; Returns: rax = 1 if background, 0 if not
; If background, removes the & from the string
check_background:
    push rbx
    mov rsi, rdi
    call strlen
    test rax, rax
    jz .cb_no
    mov rcx, rax
    dec rcx
    ; Skip trailing spaces
.cb_skip_space:
    cmp rcx, 0
    jl .cb_no
    cmp byte [rdi + rcx], ' '
    jne .cb_check
    dec rcx
    jmp .cb_skip_space
.cb_check:
    cmp byte [rdi + rcx], '&'
    jne .cb_no
    ; Make sure it's not && (look at char before), nor an escaped \&
    test rcx, rcx
    jz .cb_found
    cmp byte [rdi + rcx - 1], '&'
    je .cb_no               ; it's &&, not background &
    cmp byte [rdi + rcx - 1], '\'
    je .cb_no               ; \& is text
.cb_found:
    ; Remove the &
    mov byte [rdi + rcx], 0
    ; Trim trailing spaces
    dec rcx
.cb_trim:
    cmp rcx, 0
    jl .cb_yes
    cmp byte [rdi + rcx], ' '
    jne .cb_yes
    mov byte [rdi + rcx], 0
    dec rcx
    jmp .cb_trim
.cb_yes:
    mov rax, 1
    pop rbx
    ret
.cb_no:
    xor eax, eax
    pop rbx
    ret

; Execute a command in background (fork but don't wait)
; rdi = command string
execute_line_bg:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    mov rbp, rsp
    mov r15, rdi

    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .bg_child
    js .bg_fork_err

    ; Parent: register the bg job and print "[N] PID" like bash.
    mov r12, rax             ; save pid
    mov rdi, r12
    mov rsi, r15             ; command string
    xor edx, edx             ; running
    mov rcx, r12             ; its own group (setpgid in the child)
    call job_add             ; rax = job number (1-based), 0 on overflow
    mov r13, rax             ; save job num
    ; Print "["
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [bg_open]
    mov rdx, 1
    syscall
    ; Print job number
    mov rax, r13
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    ; Print "] "
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [bg_jobsep]
    mov rdx, 2
    syscall
    ; Print pid
    mov rax, r12
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    ; Print newline
    call write_nl

    mov qword [last_status], 0
    jmp .bg_done

.bg_child:
    ; Child process: execute the command.
    ; Move the bg child into its own process group so that any tty I/O
    ; the command attempts (e.g. vim opening /dev/tty) raises
    ; SIGTTIN/SIGTTOU. The kernel suspends the offender instead of
    ; letting it race bare for keystrokes.
    mov rax, SYS_SETPGID
    xor edi, edi             ; pid 0 = self
    xor esi, esi             ; pgid 0 = use own pid
    syscall
    ; Pretend we're not on a TTY so enable_cooked_mode / enable_raw_mode
    ; in execute_line don't reach behind the parent's back and reset
    ; bare's own termios while it is reading the next line.
    mov qword [is_tty], 0
    ; Restore default signal handling
    call restore_child_signals
    mov rdi, r15
    call execute_line
    ; If the inner child suspended (SIGTTIN etc.), execute_line returned
    ; without reaping it. Keep blocking on wait4(-1) so bg_child does
    ; NOT exit while a stopped child is alive — otherwise the kernel
    ; orphans the stopped child's pgrp and delivers SIGHUP + SIGCONT,
    ; which vim treats as fatal.
.bg_wait_remaining:
    mov rdi, -1
    xor esi, esi
    xor edx, edx             ; no WUNTRACED -> only return on real exit
    xor r10d, r10d
    call wait4_retry
    cmp rax, -4              ; EINTR: a resize must not orphan the job
    je .bg_wait_remaining
    test rax, rax
    jg .bg_wait_remaining
    mov rax, SYS_EXIT
    mov rdi, [last_status]
    syscall

.bg_fork_err:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_fork]
    mov rdx, err_fork_len
    syscall
    call log_write_buf

.bg_done:
    mov rsp, rbp
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

job_stopped_msg: db 10, "[stopped]", 10
job_stopped_msg_len equ $ - job_stopped_msg

; Restore default signal handlers (for child processes)
restore_child_signals:
    sub rsp, 160
    xor eax, eax
    mov rdi, rsp
    mov rcx, 160
    rep stosb
    mov qword [rsp], SIG_DFL
    ; Restore SIGINT to default
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGINT
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    ; Restore SIGTSTP to default
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGTSTP
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    ; Restore SIGQUIT to default
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGQUIT
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    ; Restore SIGTTIN to default so background readers stop instead of
    ; getting EIO (vim & must suspend, not die).
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGTTIN
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    ; Restore SIGTTOU to default for the same reason on output to tty
    ; from a background pgrp under TOSTOP.
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGTTOU
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    add rsp, 160
    ret

; ══════════════════════════════════════════════════════════════════════
; Execute a command line (may contain pipes)
; rdi = pointer to null-terminated line
; ══════════════════════════════════════════════════════════════════════
execute_line:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    mov rbp, rsp

    mov r15, rdi            ; save line pointer

    ; Check for pipes
    mov rsi, r15
    xor ecx, ecx            ; pipe count
.count_pipes:
    mov al, [rsi]
    test al, al
    jz .pipes_counted
    ; Skip quoted strings and escaped characters
    cmp al, '\'
    je .cp_skip_esc
    cmp al, 0x27
    je .cp_skip_sq
    cmp al, '"'
    je .cp_skip_dq
    cmp al, '|'
    jne .cp_next
    ; Make sure it's not ||
    cmp byte [rsi + 1], '|'
    je .cp_skip_dblpipe
    inc ecx
.cp_next:
    inc rsi
    jmp .count_pipes
.cp_skip_sq:
    inc rsi
.cp_sq_l:
    cmp byte [rsi], 0
    je .pipes_counted
    cmp byte [rsi], 0x27
    je .cp_next
    inc rsi
    jmp .cp_sq_l
.cp_skip_dq:
    inc rsi
.cp_dq_l:
    cmp byte [rsi], 0
    je .pipes_counted
    cmp byte [rsi], '"'
    je .cp_next
    cmp byte [rsi], '\'
    jne .cp_dq_step
    cmp byte [rsi + 1], 0
    je .cp_dq_step
    inc rsi
.cp_dq_step:
    inc rsi
    jmp .cp_dq_l
.cp_skip_dblpipe:
    add rsi, 2
    jmp .count_pipes
.cp_skip_esc:
    cmp byte [rsi + 1], 0
    je .cp_next
    add rsi, 2
    jmp .count_pipes
.pipes_counted:
    test ecx, ecx
    jnz .handle_pipes

    ; No pipes: simple command
    mov rdi, r15
    call parse_and_exec_simple

    mov rsp, rbp
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.handle_pipes:
    ; ── Multi-pipe: split by '|' into segments, fork N+1 children ──
    ; Step 1: split line by '|' (respecting quotes) into pipe_segments[]
    mov rdi, r15
    mov qword [pipe_seg_count], 0
    mov rax, [pipe_seg_count]
    mov [pipe_segments + rax*8], rdi     ; first segment
    inc qword [pipe_seg_count]
    mov rsi, rdi

.mp_scan:
    mov al, [rsi]
    test al, al
    jz .mp_scan_done
    cmp al, '\'              ; escaped: \| is text, not a pipe
    jne .mp_not_esc
    cmp byte [rsi + 1], 0
    je .mp_scan_next
    add rsi, 2
    jmp .mp_scan
.mp_not_esc:
    cmp al, 0x27             ; single quote
    je .mp_skip_sq
    cmp al, '"'
    je .mp_skip_dq
    cmp al, '|'
    jne .mp_scan_next
    ; Check for || (logical OR, not pipe)
    cmp byte [rsi + 1], '|'
    je .mp_skip_or
    ; Found pipe separator
    mov byte [rsi], 0        ; null-terminate previous segment
    inc rsi
    ; Skip leading spaces of next segment
.mp_skip_ws:
    cmp byte [rsi], ' '
    jne .mp_add_seg
    inc rsi
    jmp .mp_skip_ws
.mp_add_seg:
    mov rax, [pipe_seg_count]
    cmp rax, MAX_PIPE_SEGMENTS
    jge .mp_scan_done
    mov [pipe_segments + rax*8], rsi
    inc qword [pipe_seg_count]
    jmp .mp_scan
.mp_skip_or:
    add rsi, 2
    jmp .mp_scan
.mp_skip_sq:
    inc rsi
.mp_sq_loop:
    cmp byte [rsi], 0
    je .mp_scan_done
    cmp byte [rsi], 0x27
    je .mp_scan_next
    inc rsi
    jmp .mp_sq_loop
.mp_skip_dq:
    inc rsi
.mp_dq_loop:
    cmp byte [rsi], 0
    je .mp_scan_done
    cmp byte [rsi], '"'
    je .mp_scan_next
    cmp byte [rsi], '\'
    jne .mp_dq_step
    cmp byte [rsi + 1], 0
    je .mp_dq_step
    inc rsi
.mp_dq_step:
    inc rsi
    jmp .mp_dq_loop
.mp_scan_next:
    inc rsi
    jmp .mp_scan
.mp_scan_done:

    ; Step 2: create N-1 pipes (N = pipe_seg_count)
    mov rcx, [pipe_seg_count]
    dec rcx                  ; number of pipes needed
    test rcx, rcx
    jz .mp_single            ; shouldn't happen but safety
    mov r12, rcx             ; r12 = num pipes
    xor r13d, r13d             ; pipe index
.mp_create_pipes:
    cmp r13, r12
    jge .mp_pipes_created
    mov rax, SYS_PIPE
    lea rdi, [pipe_fds_array + r13*8]
    syscall
    test rax, rax
    jnz .pipe_error
    inc r13
    jmp .mp_create_pipes
.mp_pipes_created:

    ; Step 3: fork children for each segment. Interactive: all of them
    ; join the first one's group, which gets the terminal, so Ctrl-Z
    ; stops the whole pipe as one job (the shell used to hang on it).
    mov qword [pipe_pgid], 0
    xor r13d, r13d             ; segment index
.mp_fork_loop:
    cmp r13, [pipe_seg_count]
    jge .mp_parent_cleanup

    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .mp_child
    js .pipe_error
    ; Parent: save child pid
    mov [pipe_child_pids + r13*8], rax
    cmp qword [is_tty], 0
    je .mp_parent_next
    cmp qword [pipe_pgid], 0
    jne .mp_join
    mov [pipe_pgid], rax
.mp_join:
    mov rdi, rax
    mov rsi, [pipe_pgid]
    mov rax, SYS_SETPGID
    syscall                  ; the child does it too; either may win
    test r13, r13
    jnz .mp_parent_next
    mov rdi, [pipe_pgid]
    call tty_set_fg_pgrp
.mp_parent_next:
    inc r13
    jmp .mp_fork_loop

.mp_child:
    ; Child process for segment r13. The shell ignores SIGINT, SIGQUIT
    ; and SIGTSTP, and an ignored signal stays ignored across exec: a
    ; pipeline like `tail -f log | grep x` could not be stopped with
    ; Ctrl-C. Put the defaults back, as the single-command path does.
    cmp qword [is_tty], 0
    je .mp_child_nojc
    mov rax, SYS_SETPGID
    xor edi, edi
    mov rsi, [pipe_pgid]     ; 0 in the first child = its own pid
    syscall
    mov rdi, [pipe_pgid]
    test rdi, rdi
    jnz .mp_child_fg
    mov rax, SYS_GETPID
    syscall
    mov rdi, rax
.mp_child_fg:
    call tty_set_fg_pgrp
.mp_child_nojc:
    call restore_child_signals
    ; Set up stdin from previous pipe (if not first segment)
    test r13, r13
    jz .mp_child_no_stdin
    ; stdin = read end of pipe[r13-1]
    lea rax, [r13 - 1]
    mov edi, [pipe_fds_array + rax*8]    ; read end
    mov rax, SYS_DUP2
    xor esi, esi             ; fd 0 = stdin
    syscall

.mp_child_no_stdin:
    ; Set up stdout to next pipe (if not last segment)
    mov rax, [pipe_seg_count]
    dec rax
    cmp r13, rax
    jge .mp_child_no_stdout
    ; stdout = write end of pipe[r13]
    mov edi, [pipe_fds_array + r13*8 + 4]  ; write end
    mov rax, SYS_DUP2
    mov esi, 1               ; fd 1 = stdout
    syscall

.mp_child_no_stdout:
    ; Close ALL pipe fds in child
    xor r14d, r14d
.mp_child_close:
    cmp r14, r12
    jge .mp_child_exec
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds_array + r14*8]     ; read end
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds_array + r14*8 + 4] ; write end
    syscall
    inc r14
    jmp .mp_child_close

.mp_child_exec:
    ; Execute the command for this segment. If it returns, the command
    ; was a builtin or was not found; exit with its status (127 for a
    ; missing command, as bash), not 0.
    mov rdi, [pipe_segments + r13*8]
    call parse_and_exec_child
    mov rax, SYS_EXIT
    mov rdi, [last_status]
    syscall

.mp_parent_cleanup:
    ; Parent: close all pipe fds
    xor r13d, r13d
.mp_close_all:
    cmp r13, r12
    jge .mp_wait_all
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds_array + r13*8]
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds_array + r13*8 + 4]
    syscall
    inc r13
    jmp .mp_close_all

.mp_wait_all:
    ; Wait for all children
    sub rsp, 16
    mov qword [rsp], 0
    mov r14, [pipe_seg_count]
    xor r13d, r13d
.mp_wait_loop:
    cmp r13, r14
    jge .mp_wait_done
    mov rdi, [pipe_child_pids + r13*8]
    lea rsi, [rsp]
    xor edx, edx
    cmp qword [is_tty], 0
    je .mp_wait_one
    mov edx, WUNTRACED
.mp_wait_one:
    xor r10d, r10d
    call wait4_retry
    mov eax, [rsp]
    and eax, 0xFF
    cmp eax, 0x7F            ; stopped by Ctrl-Z
    je .mp_stopped
    inc r13
    jmp .mp_wait_loop
.mp_wait_done:
    call tty_take_back
    ; Get exit status of last child
    mov eax, [rsp]
    call decode_wait_status
    mov [last_status], rax
    add rsp, 16
    jmp .pipe_done

.mp_stopped:
    add rsp, 16
    call tty_take_back
    call post_child_restore
    ; Put the '|' back so :jobs shows the whole line (the children have
    ; their own copies by now).
    mov ecx, 1
.mp_unsplit:
    cmp rcx, [pipe_seg_count]
    jae .mp_unsplit_done
    mov rax, [pipe_segments + rcx*8]
.mp_unsplit_back:
    dec rax
    cmp byte [rax], 0
    jne .mp_unsplit_back
    mov byte [rax], '|'
    inc rcx
    jmp .mp_unsplit
.mp_unsplit_done:
    ; :fg waits for the last command and wakes the whole group
    mov rax, [pipe_seg_count]
    mov rdi, [pipe_child_pids + rax*8 - 8]
    mov rsi, r15
    mov edx, 1
    mov rcx, [pipe_pgid]
    call job_add
    mov rax, SYS_WRITE
    mov edi, 1
    lea rsi, [job_stopped_msg]
    mov edx, job_stopped_msg_len
    syscall
    mov qword [last_status], 148  ; 128 + SIGTSTP(20)
    jmp .pipe_done

.mp_single:
    mov rdi, r15
    call parse_and_exec_simple
    jmp .pipe_done

.pipe_error:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_pipe]
    mov rdx, err_pipe_len
    syscall
    call log_write_buf

.pipe_done:
.single_cmd:
    mov rsp, rbp
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Parse args and execute a simple command (no pipes)
; rdi = command string
; ══════════════════════════════════════════════════════════════════════
; Detect leading "IDENT=value" tokens in argv_ptrs and stash them in
; env_prefix_ptrs[]. Shifts argv_ptrs left so argv[0] becomes the
; first non-assignment token. argc is decremented accordingly.
;
; The assignments are applied in the child (post-fork) via
; apply_env_prefix; the parent's env_array stays untouched so the
; semantics match bash (the assignments only affect this one command).
extract_env_prefix:
    push rbx
    push r12
    mov qword [env_prefix_count], 0
    xor r12d, r12d                          ; index into argv
.eep_loop:
    cmp r12, [argc]
    jge .eep_done
    mov rbx, [argv_ptrs + r12*8]
    test rbx, rbx
    jz .eep_done
    ; Identifier: first char must be A-Z, a-z, or _.
    movzx eax, byte [rbx]
    cmp al, '_'
    je .eep_check_rest
    cmp al, 'A'
    jb .eep_done
    cmp al, 'Z'
    jbe .eep_check_rest
    cmp al, 'a'
    jb .eep_done
    cmp al, 'z'
    ja .eep_done
.eep_check_rest:
    mov rdi, rbx
    inc rdi
.eep_id_chars:
    movzx eax, byte [rdi]
    cmp al, '='
    je .eep_assignment
    cmp al, 0
    je .eep_done                          ; no '=' → not an assignment
    cmp al, '_'
    je .eep_id_ok
    cmp al, '0'
    jb .eep_done
    cmp al, '9'
    jbe .eep_id_ok
    cmp al, 'A'
    jb .eep_done
    cmp al, 'Z'
    jbe .eep_id_ok
    cmp al, 'a'
    jb .eep_done
    cmp al, 'z'
    ja .eep_done
.eep_id_ok:
    inc rdi
    jmp .eep_id_chars
.eep_assignment:
    ; Got VAR=...; record the pointer.
    mov rax, [env_prefix_count]
    cmp rax, 16
    jge .eep_done                         ; cap reached
    mov [env_prefix_ptrs + rax*8], rbx
    inc qword [env_prefix_count]
    inc r12
    jmp .eep_loop
.eep_done:
    test r12, r12
    jz .eep_ret                           ; nothing to shift
    ; Shift argv_ptrs left by r12 entries; argc -= r12.
    mov rcx, [argc]
    sub rcx, r12
    mov [argc], rcx
    xor edx, edx
.eep_shift:
    cmp rdx, rcx
    jge .eep_term
    mov rax, rdx
    add rax, r12
    mov rsi, [argv_ptrs + rax*8]
    mov [argv_ptrs + rdx*8], rsi
    mov sil, [argv_lit + rax]
    mov [argv_lit + rdx], sil
    inc rdx
    jmp .eep_shift
.eep_term:
    mov qword [argv_ptrs + rdx*8], 0
.eep_ret:
    pop r12
    pop rbx
    ret

; Apply the recorded env_prefix assignments by calling env_set_entry
; on each. Called from the CHILD just before execve so the parent's
; env_array is untouched.
apply_env_prefix:
    push rbx
    push r12
    xor r12d, r12d
.aep_loop:
    cmp r12, [env_prefix_count]
    jge .aep_done
    mov rdi, [env_prefix_ptrs + r12*8]
    call env_set_entry
    inc r12
    jmp .aep_loop
.aep_done:
    pop r12
    pop rbx
    ret

parse_and_exec_simple:
    push rbx
    push r12
    push r13

    ; Reset redirects
    mov qword [redir_count], 0

    ; Parse into argv
    mov rsi, rdi
    call parse_argv
    cmp qword [argc], 0
    je .paes_done

    ; "what is X?" — when the first token ends with a literal '?', strip
    ; the '?' and dispatch to cmd_show_info instead of executing. Has to
    ; run BEFORE glob expansion (which would otherwise treat `s?` as a
    ; glob pattern matching 2-char files in cwd) and before nick
    ; expansion (which would substitute the alias and lose the user's
    ; literal name). Only fires on argv[0]; `ls foo?` keeps its
    ; existing glob behaviour on the argument.
    mov rdi, [argv_ptrs]
    call strlen
    test eax, eax
    jz .paes_no_info
    lea rsi, [rdi + rax - 1]
    cmp byte [rsi], '?'
    jne .paes_no_info
    mov byte [rsi], 0                       ; strip the '?'
    ; rdi still points to argv[0] (strlen preserves rdi).
    call cmd_show_info
    mov qword [last_status], 0
    jmp .paes_done
.paes_no_info:

    ; Strip leading "VAR=val" tokens; saved in env_prefix_ptrs[].
    call extract_env_prefix
    cmp qword [argc], 0
    jne .paes_has_cmd
    ; Only assignments (FOO=bar): set them in the shell. They used to be
    ; dropped without a word.
    call apply_env_prefix
    mov qword [last_status], 0
    jmp .paes_done
.paes_has_cmd:

    ; Perform glob expansion on argv
    call glob_expand_argv

    ; Nick expansion: check if argv[0] is an alias
    lea rdi, [expanded_argv]
    cmp qword [expanded_argv], 0
    jne .paes_nick_expanded
    lea rdi, [argv_ptrs]
.paes_nick_expanded:
    call expand_nicks
    test rax, rax
    jz .paes_no_nick
    ; A value with ; && || | or & is a line: run it as typed.
    lea rdi, [nick_expand_buf]
    call nick_has_operator
    test eax, eax
    jnz .paes_nick_line
    ; Otherwise re-parse argv from the expansion (line_buf stays intact)
    mov qword [redir_count], 0
    lea rsi, [nick_expand_buf]
    call parse_argv
    cmp qword [argc], 0
    je .paes_done
    call glob_expand_argv
    ; Don't expand nicks again (prevents recursion)
    jmp .paes_no_nick
.paes_nick_line:
    call nick_run_line
    jmp .paes_done
.paes_no_nick:

    ; Check builtins (use expanded_argv if glob expanded)
    mov rdi, [expanded_argv]
    test rdi, rdi
    jnz .paes_use_expanded
    mov rdi, [argv_ptrs]
.paes_use_expanded:
    cmp qword [redir_count], 0
    je .paes_plain_builtin
    call run_builtin_redirected    ; `pwd > f` writes to f
    jmp .paes_builtin_checked
.paes_plain_builtin:
    call check_builtin
.paes_builtin_checked:
    test rax, rax
    jnz .paes_done          ; was a builtin

    ; Check if command is a bookmark name (auto-cd)
    lea r13, [expanded_argv]
    cmp qword [expanded_argv], 0
    jne .paes_chk_bm
    lea r13, [argv_ptrs]
.paes_chk_bm:
    mov rdi, [r13]
    test rdi, rdi
    jz .paes_done
    xor ecx, ecx
.paes_bm_loop:
    cmp rcx, [bm_count]
    jge .paes_not_bm
    push rcx
    push rdi
    mov rsi, [bm_names + rcx*8]
    call strcmp
    pop rdi
    pop rcx
    test rax, rax
    jz .paes_bm_cd
    inc rcx
    jmp .paes_bm_loop
.paes_bm_cd:
    ; cd to bookmark path
    mov rdi, [bm_paths + rcx*8]
    call chdir_logical
    test rax, rax
    js .paes_not_bm
    call cwd_changed
    call add_dir_history
    mov qword [last_status], 0
    jmp .paes_done
.paes_not_bm:

    ; Check if command is a directory (auto-cd)
    mov rdi, [r13]
    sub rsp, 144            ; stat buffer
    mov rax, SYS_STAT
    mov rsi, rsp
    syscall
    test rax, rax
    js .paes_not_dir
    ; Check if it's a directory (mode & S_IFMT == S_IFDIR)
    mov eax, [rsp + 24]     ; st_mode
    and eax, 0xF000
    cmp eax, 0x4000         ; S_IFDIR
    jne .paes_not_dir
    ; A folder named like a program (./test, ./man) used to win over
    ; the program. A bare name found in the program list runs it; the
    ; list is only searched in this rare case.
    mov rdi, [r13]
.paes_ad_slash:
    mov al, [rdi]
    test al, al
    jz .paes_ad_name
    cmp al, '/'
    je .paes_ad_cd
    inc rdi
    jmp .paes_ad_slash
.paes_ad_name:
    mov rdi, [r13]
    call init_exe_cache.iec_is_dup
    test eax, eax
    jnz .paes_not_dir
    ; A script and -c never load the program list, so there every folder
    ; still won: `test -d x` in a project with a test/ folder did a cd
    ; and reported success. With no list, ask PATH.
    cmp qword [exe_cache_pos], 0
    jne .paes_ad_cd
    mov rdi, [r13]
    call find_in_path
    test rax, rax
    jnz .paes_not_dir
.paes_ad_cd:
    add rsp, 144
    mov rdi, [r13]
    call chdir_logical
    test rax, rax
    js .paes_cd_fail
    call cwd_changed
    call add_dir_history
    mov qword [last_status], 0
    jmp .paes_done
.paes_cd_fail:
    mov qword [last_status], 1
    jmp .paes_done
.paes_not_dir:
    add rsp, 144

    ; External command: fork and exec. The terminal goes to line mode
    ; (ICANON + ECHO + ISIG) first: set after the fork, it could land
    ; after the child had set raw mode, and undo it.
    call enable_cooked_mode
    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .child_exec
    js .fork_error

    ; Parent: block wait
    mov [child_pid], rax
    mov r13, rax             ; save child pid
    ; Foreground job control: put child in its own process group and
    ; hand the controlling terminal to that pgrp. Both setpgid calls
    ; race-free (parent + child both call it; whichever wins, the
    ; result is the same). Without this, the controlling tty's tpgid
    ; stays as bare's pgrp, which breaks tools that read /proc/PID/stat
    ; to find the foreground process (e.g. tile's exec-here action).
    ; Only an interactive shell does this (job control). A script and a
    ; background job keep the command in their own group, as bash does:
    ; Ctrl-C then reaches a script's command, and :fg can wake a
    ; background job's command (it hung in a group :fg never woke).
    cmp qword [is_tty], 0
    je .paes_no_jobctl
    mov rax, SYS_SETPGID
    mov rdi, r13             ; child pid
    mov rsi, r13             ; pgid = child pid
    syscall                  ; ignore errors (race with child's own setpgid is fine)
    mov rdi, r13
    call tty_set_fg_pgrp     ; tcsetpgrp(0, child_pid)
.paes_no_jobctl:
    sub rsp, 16
    ; Blocking wait; WUNTRACED (see Ctrl-Z) only with job control
    mov rdi, r13
    lea rsi, [rsp]
    xor edx, edx
    cmp qword [is_tty], 0
    je .paes_wait
    mov edx, WUNTRACED
.paes_wait:
    xor r10d, r10d
    call wait4_retry

    ; Check if child was stopped (WIFSTOPPED: status & 0xFF == 0x7F)
    mov eax, [rsp]
    mov ecx, eax
    and ecx, 0xFF
    cmp ecx, 0x7F
    je .paes_stopped
    ; Normal exit, or killed by a signal (Ctrl-C = 130)
    call decode_wait_status
    mov [last_status], rax
    add rsp, 16
    ; Take the terminal back before restoring raw mode.
    call tty_take_back
    call post_child_restore
    call enable_raw_mode
    jmp .paes_done

.paes_stopped:
    ; Child was stopped by Ctrl-Z, add to job table
    add rsp, 16
    call tty_take_back
    call post_child_restore
    call enable_raw_mode
    mov rdi, r13             ; pid
    lea rsi, [line_buf]      ; command string
    mov edx, 1               ; stopped
    mov rcx, r13             ; its group
    call job_add
    ; Print job notification
    call write_nl
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.stopped_msg]
    mov rdx, .stopped_msg_len
    syscall
    mov qword [last_status], 148  ; 128 + SIGTSTP(20)
    jmp .paes_done

.stopped_msg: db 10, "[stopped]", 10
.stopped_msg_len equ $ - .stopped_msg

.child_exec:
    ; Race-free pair with parent's setpgid: whichever side wins, the
    ; child ends up in its own pgrp == its own pid. It takes the
    ; terminal itself too: if the parent was slower, a command that read
    ; the terminal at once got SIGTTIN and a false "[stopped]". SIGTTOU
    ; is still ignored here, so this cannot stop us.
    cmp qword [is_tty], 0
    je .child_no_jobctl
    mov rax, SYS_SETPGID
    xor edi, edi             ; pid 0 = self
    xor esi, esi             ; pgid 0 = use own pid
    syscall
    mov rax, SYS_GETPID
    syscall
    mov rdi, rax
    call tty_set_fg_pgrp
.child_no_jobctl:
    ; Restore default signals in child (SIG_DFL for SIGTSTP etc.)
    call restore_child_signals
    call parse_and_exec_child_argv
    ; If we get here, exec failed
    mov rax, SYS_EXIT
    mov edi, 127
    syscall

.fork_error:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_fork]
    mov rdx, err_fork_len
    syscall
    call log_write_buf
    mov qword [last_status], 1

.paes_done:
    pop r13
    pop r12
    pop rbx
    ret

; Parse and exec for pipe children (needs to parse argv first)
parse_and_exec_child:
    push rbx
    push r12
    mov qword [redir_count], 0
    mov r12, rdi                     ; remember original segment text
    mov rsi, rdi
    call parse_argv
    cmp qword [argc], 0
    je .paec_done
    ; X=1 cmd in a pipe: we are the child, so set X here. It used to be
    ; "command not found: X=1".
    call extract_env_prefix
    call apply_env_prefix
    cmp qword [argc], 0
    je .paec_done
    call glob_expand_argv
    ; Nick expansion: pipe segments deserve the same alias treatment
    ; as a bare command. Without this, `apts chrome | less` failed
    ; with "command not found: apts" even though `apts` exists in
    ; ~/.barerc. Mirror parse_and_exec_simple: feed argv to
    ; expand_nicks, and on hit re-parse the rewritten segment.
    lea rdi, [expanded_argv]
    cmp qword [expanded_argv], 0
    jne .paec_nick_use_expanded
    lea rdi, [argv_ptrs]
.paec_nick_use_expanded:
    call expand_nicks
    test rax, rax
    jz .paec_no_nick
    ; A value with ; && || | or & is a line: run it here in the pipe
    ; child, terminal mode switches off, and exit with its status.
    lea rdi, [nick_expand_buf]
    call nick_has_operator
    test eax, eax
    jnz .paec_nick_line
    mov qword [redir_count], 0
    ; Re-parse from the expansion itself. Before v0.2.48 it was copied
    ; over line_buf, and re-parsing from r12 (a segment pointer 9+
    ; bytes into line_buf) read the middle of the new text: "command
    ; not found: lor=auto" for `... | grep five`.
    lea rsi, [nick_expand_buf]
    mov r12, rsi
    call parse_argv
    cmp qword [argc], 0
    je .paec_done
    call glob_expand_argv
    jmp .paec_no_nick
.paec_nick_line:
    mov qword [is_tty], 0
    call nick_run_line
    mov rax, SYS_EXIT
    mov rdi, [last_status]
    syscall
.paec_no_nick:
    ; A builtin in a pipe (history | head, pwd | cat) runs here in the
    ; child, with its redirections; it used to be "command not found".
    mov rdi, [expanded_argv]
    test rdi, rdi
    jnz .paec_bi_name
    mov rdi, [argv_ptrs]
.paec_bi_name:
    call is_builtin_name
    test eax, eax
    jz .paec_external
    call apply_redirects
    test rax, rax
    js .paec_bi_fail
    mov rdi, [expanded_argv]
    test rdi, rdi
    jnz .paec_bi_run
    mov rdi, [argv_ptrs]
.paec_bi_run:
    call check_builtin
    mov rax, SYS_EXIT
    mov rdi, [last_status]
    syscall
.paec_bi_fail:
    mov rax, SYS_EXIT
    mov edi, 1
    syscall
.paec_external:
    call parse_and_exec_child_argv
.paec_done:
    pop r12
    pop rbx
    ret

; Execute argv (already parsed). Called in child process.
parse_and_exec_child_argv:
    ; Redirections, in the order written. One that fails stops the
    ; command (status 1) instead of running it with the wrong input.
    call apply_redirects
    test rax, rax
    jns .redirs_applied
    mov rax, SYS_EXIT
    mov edi, 1
    syscall
.redirs_applied:

    ; Use expanded_argv if available, otherwise argv_ptrs
    lea rbx, [expanded_argv]
    cmp qword [expanded_argv], 0
    jne .use_expanded_exec
    lea rbx, [argv_ptrs]
.use_expanded_exec:

    ; Try to find the command
    mov rdi, [rbx]

    ; If it contains '/', use as-is
    mov rsi, rdi
.check_slash:
    mov al, [rsi]
    test al, al
    jz .search_path
    cmp al, '/'
    je .do_exec
    inc rsi
    jmp .check_slash

.search_path:
    ; Search PATH for the command
    call find_in_path
    test rax, rax
    jz .search_path_miss
    lea rdi, [exec_path]

.do_exec:
    ; Apply any "VAR=val ..." prefix collected by extract_env_prefix
    ; in the child only — parent's env_array stays untouched. Save
    ; rdi (path) across the call.
    push rdi
    call apply_env_prefix
    pop rdi
    ; execve(path, argv, envp)
    mov rax, SYS_EXECVE
    ; rdi = path (already set)
    mov rsi, rbx             ; argv array (expanded or original)
    lea rdx, [env_array]     ; use custom env
    syscall
    ; If we get here, exec failed

    ; A program file with no #! line: run it with /bin/sh, as other
    ; shells do. It used to open in the editor.
    cmp rax, -8                   ; ENOEXEC
    jne .exec_not_script
    mov r12, rdi                  ; the file (syscall keeps rdi)
    xor ecx, ecx
.sh_count:
    cmp qword [rbx + rcx*8], 0
    je .sh_counted
    inc rcx
    jmp .sh_count
.sh_counted:
    lea rax, [rcx*8 + 16 + 15]    ; "sh", file, argv[1..], NULL
    and rax, ~15
    sub rsp, rax
    lea rax, [.sh_name]
    mov [rsp], rax
    mov [rsp + 8], r12
    mov edx, 1
.sh_copy:
    mov rax, [rbx + rdx*8]
    mov [rsp + rdx*8 + 8], rax
    test rax, rax
    jz .sh_exec
    inc rdx
    jmp .sh_copy
.sh_exec:
    lea rdi, [.sh_path]
    mov rsi, rsp
    lea rdx, [env_array]
    mov rax, SYS_EXECVE
    syscall
    mov rax, SYS_EXIT
    mov edi, 126
    syscall
.sh_path: db "/bin/sh", 0
.sh_name: db "sh", 0
.exec_not_script:

    ; Auto-open: typed name resolves to a regular non-executable file
    ; → dispatch via the bare-open helper, which queries xdg-mime for
    ; a registered handler, then falls back to $EDITOR for text files.
    ; If bare-open isn't installed (execve fails), we fall through to
    ; bare's own $EDITOR/vim path so the legacy behaviour still works
    ; on a stripped-down system.
    ;
    ; The filename can be absolute (/path/file), relative (sub/file),
    ; or bare (foo.hl) — stat() resolves all three against CWD/abs.
    ; Earlier code required a '/' as a heuristic for "this is a path",
    ; which made `WitchCraft.hl` fall through to "command not found".
    mov r12, [rbx]                ; argv[0]
    jmp .ae_stat
.search_path_miss:
    ; Cmd not in PATH: try it as a CWD-relative file (auto-open path).
    ; This is what makes `WitchCraft.hl` open in the registered
    ; handler instead of erroring with "command not found".
    mov r12, [rbx]
.ae_stat:
    sub rsp, 144
    mov rax, SYS_STAT
    mov rdi, r12
    mov rsi, rsp
    syscall
    test rax, rax
    js .ae_drop_stat
    mov eax, [rsp + 24]           ; st_mode
    add rsp, 144
    and eax, 0o170000             ; S_IFMT
    cmp eax, 0o100000             ; S_IFREG
    jne .exec_notfound

    ; Try the bare-open helper first. It does mime-aware dispatch:
    ;   xdg-mime query filetype → registered handler? → exec xdg-open
    ;   no handler + text mime → exec $EDITOR
    ;   no handler + non-text → fail with message
    ; All extension-specific routing lives in xdg-mime, not here.
    ;
    ; Resolve via PATH so ~/bin/bare-open works without root install
    ; (CHasm symlink convention) AND /usr/local/bin/bare-open works
    ; after `sudo make install`.
    lea rdi, [.ae_bareopen_name]
    call find_in_path
    test rax, rax
    jz .ae_no_bareopen
    sub rsp, 32
    lea rax, [exec_path]
    mov [rsp], rax
    mov [rsp + 8], r12
    mov qword [rsp + 16], 0
    mov rdi, rax
    mov rsi, rsp
    lea rdx, [env_array]
    mov rax, SYS_EXECVE
    syscall
    add rsp, 32
.ae_no_bareopen:
    ; bare-open not on PATH. Fall through to bare's built-in
    ; $EDITOR/vim path so file-open still works on minimal systems.

    ; Find $EDITOR
    xor r13d, r13d
    xor ecx, ecx
.ae_find_editor:
    cmp rcx, [env_count]
    jge .ae_editor_fallback
    mov rsi, [env_array + rcx*8]
    test rsi, rsi
    jz .ae_fe_next
    cmp dword [rsi], 'EDIT'
    jne .ae_fe_next
    cmp word [rsi+4], 'OR'
    jne .ae_fe_next
    cmp byte [rsi+6], '='
    jne .ae_fe_next
    lea r13, [rsi+7]
    cmp byte [r13], 0
    jne .ae_have_editor
    xor r13d, r13d
    jmp .ae_editor_fallback
.ae_fe_next:
    inc rcx
    jmp .ae_find_editor
.ae_editor_fallback:
    lea r13, [.ae_vim_path]
.ae_have_editor:
    ; If editor path has no '/', resolve via PATH; on miss fall back to vim
    mov rsi, r13
.ae_ed_slash_scan:
    mov al, [rsi]
    test al, al
    jz .ae_ed_search
    cmp al, '/'
    je .ae_exec_editor
    inc rsi
    jmp .ae_ed_slash_scan
.ae_ed_search:
    mov rdi, r13
    call find_in_path
    test rax, rax
    jz .ae_ed_use_vim
    lea r13, [exec_path]
    jmp .ae_exec_editor
.ae_ed_use_vim:
    lea r13, [.ae_vim_path]
.ae_exec_editor:
    sub rsp, 32
    mov [rsp], r13
    mov [rsp + 8], r12
    mov qword [rsp + 16], 0
    mov rdi, r13
    mov rsi, rsp
    lea rdx, [env_array]
    mov rax, SYS_EXECVE
    syscall
    add rsp, 32
    jmp .exec_notfound
.ae_drop_stat:
    add rsp, 144
    jmp .exec_notfound
.ae_vim_path: db "/usr/bin/vim", 0
.ae_bareopen_name: db "bare-open", 0

.exec_notfound:
    ; Print error
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_exec]
    mov rdx, err_exec_len
    syscall
    call log_write_buf
    ; Print command name
    mov rsi, [rbx]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 2
    mov rsi, [rbx]
    syscall
    call log_write_buf
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [newline]
    mov rdx, 1
    syscall
    call log_write_buf
    ; Suggest similar commands (TTY only)
    cmp qword [is_tty], 0
    je .exec_nf_skip
    mov rdi, [rbx]
    call suggest_correction
.exec_nf_skip:
    mov qword [last_status], 127   ; command not found, as in bash
    ret

; ══════════════════════════════════════════════════════════════════════
; parse_argv — rsi = one command, already expanded. Splits it into words
; (argv_ptrs, argc) and redirections (redir_* list), copying each word
; into argv_buf with its quotes and backslashes removed. The input is
; not modified.
;   words   a word may mix plain, '...', "..." and \c parts: --opt="x y",
;           'it''s' and a\ b are one word each. "" is an empty word.
;           Inside "..." only \" \\ \$ \` are escapes.
;   redirs  [n]> [n]>> [n]< [n]>&m &> &>> <<< ; a target may be quoted,
;           and a word can touch one: echo q>f.
; argv_lit[i] = 1 when word i had a quoted or escaped part, so glob
; leaves "*.txt" alone. More than MAX_ARGS words: an error, argc = 0.
; ══════════════════════════════════════════════════════════════════════
parse_argv:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rdi, rsi                   ; read pointer
    lea r13, [argv_buf]            ; write pointer
    xor r12d, r12d                 ; argc
    mov qword [redir_count], 0
.pa_next:
    movzx eax, byte [rdi]
    cmp al, ' '
    je .pa_blank
    cmp al, 9
    je .pa_blank
    test al, al
    jz .pa_done
    cmp al, 10
    je .pa_done
    mov edx, -1                    ; no fd number given
    cmp al, '&'
    jne .pa_not_amp
    cmp byte [rdi + 1], '>'
    jne .pa_word                   ; a lone & here is text
    add rdi, 2                     ; &> file / &>> file: stdout, then 2>&1
    mov ecx, RK_WRITE
    cmp byte [rdi], '>'
    jne .pa_amp_target
    inc rdi
    mov ecx, RK_APPEND
.pa_amp_target:
    push rcx
    call .pa_target
    pop rcx
    mov edx, 1
    call .pa_add_redir
    mov edx, 2
    mov ecx, RK_DUP
    mov eax, 1
    call .pa_add_redir
    jmp .pa_next
.pa_not_amp:
    cmp al, '0'
    jb .pa_no_digit
    cmp al, '9'
    ja .pa_no_digit
    movzx ecx, byte [rdi + 1]
    cmp cl, '>'
    je .pa_digit
    cmp cl, '<'
    jne .pa_word
.pa_digit:
    sub eax, '0'
    mov edx, eax                   ; 2> etc.
    inc rdi
    movzx eax, byte [rdi]
    jmp .pa_redir_op
.pa_no_digit:
    cmp al, '>'
    je .pa_redir_op
    cmp al, '<'
    je .pa_redir_op
    jmp .pa_word

.pa_redir_op:                      ; al = '>' or '<' at rdi, edx = fd or -1
    cmp al, '<'
    je .pa_in
    inc rdi
    cmp edx, -1
    jne .pa_out_fd
    mov edx, 1
.pa_out_fd:
    mov ecx, RK_WRITE
    movzx eax, byte [rdi]
    cmp al, '>'
    jne .pa_out_amp
    inc rdi
    mov ecx, RK_APPEND
    jmp .pa_out_target
.pa_out_amp:
    cmp al, '&'                    ; >&n: make fd a copy of n
    jne .pa_out_target
    movzx eax, byte [rdi + 1]
    cmp al, '0'
    jb .pa_out_target
    cmp al, '9'
    ja .pa_out_target
    add rdi, 2
    sub eax, '0'
    mov ecx, RK_DUP
    call .pa_add_redir
    jmp .pa_next
.pa_out_target:
    push rcx
    push rdx
    call .pa_target
    pop rdx
    pop rcx
    call .pa_add_redir
    jmp .pa_next
.pa_in:
    inc rdi
    cmp edx, -1
    jne .pa_in_fd
    xor edx, edx
.pa_in_fd:
    mov ecx, RK_READ
    cmp byte [rdi], '<'
    jne .pa_in_target
    inc rdi                        ; << (no here-documents): read a file
    cmp byte [rdi], '<'
    jne .pa_in_target
    inc rdi                        ; <<< here-string
    mov ecx, RK_HERE
.pa_in_target:
    push rcx
    push rdx
    call .pa_target
    pop rdx
    pop rcx
    call .pa_add_redir
    jmp .pa_next

.pa_blank:
    inc rdi
    jmp .pa_next

.pa_word:
    cmp r12, MAX_ARGS
    jae .pa_too_many
    call .pa_read_word             ; rax = the word, r15b = quoted
    mov [argv_ptrs + r12*8], rax
    mov [argv_lit + r12], r15b
    inc r12
    jmp .pa_next
.pa_too_many:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_too_many_args]
    mov rdx, err_too_many_args_len
    syscall
    xor r12d, r12d
    mov qword [redir_count], 0
    mov qword [last_status], 1
.pa_done:
    mov qword [argv_ptrs + r12*8], 0
    mov [argc], r12
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Skip blanks and read one word as a redirect target: rax = the word, or
; 0 when the line ends or another redirect follows.
.pa_target:
    movzx eax, byte [rdi]
    cmp al, ' '
    je .pat_skip
    cmp al, 9
    je .pat_skip
    test al, al
    jz .pat_none
    cmp al, 10
    je .pat_none
    cmp al, '>'
    je .pat_none
    cmp al, '<'
    je .pat_none
    jmp .pa_read_word
.pat_skip:
    inc rdi
    jmp .pa_target
.pat_none:
    xor eax, eax
    ret

; Copy one word from rdi to r13, dropping quotes and backslashes. Stops
; at a blank, > or < outside quotes, or the end. rax = the copy
; (NUL-terminated), r15b = 1 if a part was quoted or escaped.
.pa_read_word:
    mov rax, r13
    xor r15d, r15d
.prw_loop:
    movzx ecx, byte [rdi]
    test cl, cl
    jz .prw_end
    cmp cl, 10
    je .prw_end
    cmp cl, ' '
    je .prw_end
    cmp cl, 9
    je .prw_end
    cmp cl, '>'
    je .prw_end
    cmp cl, '<'
    je .prw_end
    cmp cl, '\'
    je .prw_escape
    cmp cl, 0x27
    je .prw_squote
    cmp cl, '"'
    je .prw_dquote
    mov [r13], cl
    inc r13
    inc rdi
    jmp .prw_loop
.prw_escape:
    movzx ecx, byte [rdi + 1]
    test cl, cl
    jz .prw_lone_bs
    mov r15b, 1
    add rdi, 2
    mov [r13], cl
    inc r13
    jmp .prw_loop
.prw_lone_bs:                      ; a backslash at the very end stays
    mov byte [r13], '\'
    inc r13
    inc rdi
    jmp .prw_loop
.prw_squote:
    mov r15b, 1
    inc rdi
.prw_sq:
    movzx ecx, byte [rdi]
    test cl, cl
    jz .prw_end                    ; unterminated: take what is there
    inc rdi
    cmp cl, 0x27
    je .prw_loop
    mov [r13], cl
    inc r13
    jmp .prw_sq
.prw_dquote:
    mov r15b, 1
    inc rdi
.prw_dq:
    movzx ecx, byte [rdi]
    test cl, cl
    jz .prw_end
    inc rdi
    cmp cl, '"'
    je .prw_loop
    cmp cl, '\'
    jne .prw_dq_put
    movzx r8d, byte [rdi]
    cmp r8b, '"'
    je .prw_dq_esc
    cmp r8b, '\'
    je .prw_dq_esc
    cmp r8b, '$'
    je .prw_dq_esc
    cmp r8b, '`'
    je .prw_dq_esc
    jmp .prw_dq_put                ; any other \c keeps its backslash
.prw_dq_esc:
    mov cl, r8b
    inc rdi
.prw_dq_put:
    mov [r13], cl
    inc r13
    jmp .prw_dq
.prw_end:
    mov byte [r13], 0
    inc r13
    ret

; edx = fd, ecx = kind, rax = target text or source fd. Appends one
; redirection; past MAX_REDIR the rest are dropped.
.pa_add_redir:
    mov r8, [redir_count]
    cmp r8, MAX_REDIR
    jae .par_full
    mov [redir_fd + r8*4], edx
    mov [redir_kind + r8], cl
    mov [redir_arg + r8*8], rax
    inc qword [redir_count]
.par_full:
    ret

; ══════════════════════════════════════════════════════════════════════
; apply_redirects — applies redir_* in the order written, so `>f 2>&1`
; sends both to f and `2>&1 >f` only stdout. A file that cannot be
; opened is an error: rax = -1 after a message, and the caller must not
; run the command (it used to read the shell's own stdin, or print to
; the terminal with status 0). rax = 0 when all were applied.
; ══════════════════════════════════════════════════════════════════════
apply_redirects:
    push rbx
    push r12
    xor r12d, r12d
.ar_loop:
    cmp r12, [redir_count]
    jae .ar_ok
    movzx eax, byte [redir_kind + r12]
    mov rbx, [redir_arg + r12*8]
    cmp al, RK_DUP
    je .ar_dup
    test rbx, rbx
    jz .ar_missing
    cmp al, RK_HERE
    je .ar_here
    cmp al, RK_READ
    je .ar_read
    mov esi, O_WRONLY | O_CREAT | O_TRUNC
    cmp al, RK_APPEND
    jne .ar_open_w
    mov esi, O_WRONLY | O_CREAT | O_APPEND
.ar_open_w:
    mov edx, 0o644
    jmp .ar_open
.ar_read:
    xor esi, esi
    xor edx, edx
.ar_open:
    mov rdi, rbx
    mov eax, SYS_OPEN
    syscall
    test eax, eax
    js .ar_open_fail
    mov edi, eax
    mov esi, [redir_fd + r12*4]
    cmp edi, esi
    je .ar_next
    push rdi
    mov eax, SYS_DUP2
    syscall
    pop rdi
    mov eax, SYS_CLOSE
    syscall
    jmp .ar_next
.ar_dup:
    mov edi, ebx                   ; source fd
    mov esi, [redir_fd + r12*4]
    mov eax, SYS_DUP2
    syscall
    jmp .ar_next
.ar_here:
    mov rax, SYS_PIPE
    lea rdi, [pipe_fds]
    syscall
    test rax, rax
    jnz .ar_next
    mov rdi, rbx
    call strlen
    mov rdx, rax
    mov eax, SYS_WRITE
    mov edi, [pipe_fds + 4]
    mov rsi, rbx
    syscall
    mov eax, SYS_WRITE
    mov edi, [pipe_fds + 4]
    lea rsi, [newline]
    mov edx, 1
    syscall
    mov eax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall
    mov eax, SYS_DUP2
    mov edi, [pipe_fds]
    mov esi, [redir_fd + r12*4]
    syscall
    mov eax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall
.ar_next:
    inc r12
    jmp .ar_loop
.ar_ok:
    xor eax, eax
    jmp .ar_ret
.ar_open_fail:
    mov rax, SYS_WRITE             ; "bare: FILE: cannot open"
    mov rdi, 2
    lea rsi, [bare_prefix_msg]
    mov rdx, 6
    syscall
    mov rdi, rbx
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 2
    mov rsi, rbx
    syscall
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_cannot_open]
    mov rdx, err_cannot_open_len
    syscall
    mov rax, -1
    jmp .ar_ret
.ar_missing:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_redir_target]
    mov rdx, err_redir_target_len
    syscall
    mov rax, -1
.ar_ret:
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; run_builtin_redirected — the builtin check for a command with
; redirections, in the shell itself: saves fds 0-2, applies the
; redirections, runs check_builtin, puts the fds back. `pwd > f` used to
; print to the terminal. rdi = command name. Returns rax as check_builtin
; (1 = it was a builtin); 1 also when a redirection failed (status 1).
; ══════════════════════════════════════════════════════════════════════
run_builtin_redirected:
    push rbx
    push r12
    push r13
    push r14
    mov r14, rdi
    ; Only builtins: a plain command applies its redirections in the
    ; child, after the fork.
    call is_builtin_name
    test eax, eax
    jz .rbr_ret
    xor ebx, ebx                   ; save fds 0..2 above 9
.rbr_save:
    mov eax, SYS_FCNTL
    mov edi, ebx
    mov esi, F_DUPFD_CLOEXEC
    mov edx, 10
    syscall
    mov [saved_std_fds + rbx*4], eax
    inc ebx
    cmp ebx, 3
    jb .rbr_save
    call apply_redirects
    mov r13, rax
    test rax, rax
    js .rbr_restore
    mov rdi, r14
    call check_builtin
    mov r13, rax
.rbr_restore:
    xor ebx, ebx
.rbr_put_back:
    mov edi, [saved_std_fds + rbx*4]
    test edi, edi
    js .rbr_pb_next
    mov esi, ebx
    mov eax, SYS_DUP2
    syscall
    mov edi, [saved_std_fds + rbx*4]
    mov eax, SYS_CLOSE
    syscall
.rbr_pb_next:
    inc ebx
    cmp ebx, 3
    jb .rbr_put_back
    mov rax, r13
    test rax, rax
    jns .rbr_ret
    mov qword [last_status], 1     ; a redirection failed: nothing ran
    mov eax, 1
.rbr_ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; put_escaped — rcx = NUL-terminated text from an expansion ($VAR,
; $(...), ~). Appends it at rdi + r12 (r12 advances, never past r14),
; escaped so the parser reads it as text: output can no longer start a
; pipe or a redirect or close a quote. [esc_mode]:
;   0  outside quotes: \ before \ ' " ; & | < > $ ` ; a newline becomes a
;      space. Spaces still split words and globs still match, as in bash.
;   1  inside "...": \ before " \ $ ` only.
;   2  one word outside quotes (~): as 0, and spaces and tabs escaped too.
; Clobbers rax, rcx, rdx.
; ══════════════════════════════════════════════════════════════════════
put_escaped:
.pe_loop:
    movzx eax, byte [rcx]
    test al, al
    jz .pe_done
    cmp byte [esc_mode], 1
    je .pe_dq
    cmp al, 10
    jne .pe_uq
    mov al, ' '
    cmp byte [esc_mode], 2
    je .pe_esc
    jmp .pe_plain
.pe_uq:
    cmp byte [esc_mode], 2
    jne .pe_uq_set
    cmp al, ' '
    je .pe_esc
    cmp al, 9
    je .pe_esc
.pe_uq_set:
    cmp al, '\'
    je .pe_esc
    cmp al, 0x27
    je .pe_esc
    cmp al, '"'
    je .pe_esc
    cmp al, ';'
    je .pe_esc
    cmp al, '&'
    je .pe_esc
    cmp al, '|'
    je .pe_esc
    cmp al, '<'
    je .pe_esc
    cmp al, '>'
    je .pe_esc
    cmp al, '$'
    je .pe_esc
    cmp al, '`'
    je .pe_esc
    jmp .pe_plain
.pe_dq:
    cmp al, '"'
    je .pe_esc
    cmp al, '\'
    je .pe_esc
    cmp al, '$'
    je .pe_esc
    cmp al, '`'
    je .pe_esc
    jmp .pe_plain
.pe_esc:
    lea rdx, [r12 + 1]
    cmp rdx, r14
    jae .pe_done
    mov byte [rdi + r12], '\'
    inc r12
.pe_plain:
    cmp r12, r14
    jae .pe_done
    mov [rdi + r12], al
    inc r12
    inc rcx
    jmp .pe_loop
.pe_done:
    ret

; is_builtin_name — rdi = command name. eax = 1 if check_builtin would
; run it in the shell (the names in builtin_names, or a :command).
is_builtin_name:
    push rbx
    push r12
    mov r12, rdi
    cmp byte [rdi], ':'
    je .ibn_yes
    lea rbx, [builtin_names]
.ibn_loop:
    mov rsi, [rbx]
    test rsi, rsi
    jz .ibn_no
    mov rdi, r12
    call strcmp
    test eax, eax
    jz .ibn_yes
    add rbx, 8
    jmp .ibn_loop
.ibn_yes:
    mov eax, 1
    jmp .ibn_ret
.ibn_no:
    xor eax, eax
.ibn_ret:
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Check and execute builtin commands
; rdi = command name (from expanded_argv or argv_ptrs)
; Returns: rax = 1 if builtin was handled, 0 if not
; ══════════════════════════════════════════════════════════════════════
check_builtin:
    push rbx
    push r12

    ; Use expanded_argv if available for builtins
    lea r12, [expanded_argv]
    cmp qword [expanded_argv], 0
    jne .bi_use_expanded
    lea r12, [argv_ptrs]
.bi_use_expanded:

    mov rdi, [r12]

    ; "cd"
    lea rsi, [str_cd]
    call strcmp
    test rax, rax
    jz .bi_cd

    ; "exit"
    mov rdi, [r12]
    lea rsi, [str_exit]
    call strcmp
    test rax, rax
    jz .bi_exit

    ; "pwd"
    mov rdi, [r12]
    lea rsi, [str_pwd]
    call strcmp
    test rax, rax
    jz .bi_pwd

    ; "export"
    mov rdi, [r12]
    lea rsi, [str_export]
    call strcmp
    test rax, rax
    jz .bi_export

    ; "unset"
    mov rdi, [r12]
    lea rsi, [str_unset]
    call strcmp
    test rax, rax
    jz .bi_unset

    ; "history"
    mov rdi, [r12]
    lea rsi, [str_history]
    call strcmp
    test rax, rax
    jz .bi_history

    ; "pushd"
    mov rdi, [r12]
    lea rsi, [str_pushd]
    call strcmp
    test rax, rax
    jz .bi_pushd

    ; "popd"
    mov rdi, [r12]
    lea rsi, [str_popd]
    call strcmp
    test rax, rax
    jz .bi_popd

    ; "exec" — replace bare's process image with the given command.
    ; POSIX semantics: `exec PROG [ARGS...]` calls execve directly with
    ; no intervening fork, so bare is gone after a successful exec.
    ; On exec failure (program not found, permission denied), prints
    ; an error and returns to the prompt — the shell stays alive.
    ; Issue isene/bare#9.
    mov rdi, [r12]
    lea rsi, [str_exec]
    call strcmp
    test rax, rax
    jz .bi_exec

    ; Check for colon commands (starts with ':')
    mov rdi, [r12]
    cmp byte [rdi], ':'
    je .bi_colon

    ; Not a builtin
    xor eax, eax
    pop r12
    pop rbx
    ret

.bi_cd:
    mov rdi, [r12 + 8]       ; arg1
    test rdi, rdi
    jnz .cd_check_dash
    ; No arg: go to HOME (the live one: export HOME=... counts)
    lea rdi, [exp_home_name]
    call lookup_env_var
    test rax, rax
    jz .cd_done
    mov rdi, rax
    jmp .cd_dir
.cd_check_dash:
    ; Check for "cd -" (go to previous directory)
    cmp byte [rdi], '-'
    jne .cd_check_num
    jmp .cd_is_dash
.cd_check_num:
    ; Check for "cd N" (jump to Nth entry from :dirs). All digits only:
    ; `cd 1stuff` used to jump to history entry 1.
    mov rsi, rdi
.cd_digits:
    movzx eax, byte [rsi]
    test al, al
    jz .cd_all_digits
    sub al, '0'
    cmp al, 9
    ja .cd_dir
    inc rsi
    jmp .cd_digits
.cd_all_digits:
    ; It's a number, parse and look up in dir_history
    push rdi
    call parse_int
    pop rdi
    cmp rax, [dir_hist_count]
    jge .cd_dir              ; out of range, treat as path
    mov rdi, [dir_history + rax*8]
    test rdi, rdi
    jz .cd_done
    jmp .cd_dir
.cd_is_dash:
    cmp byte [rdi + 1], 0
    jne .cd_dir
    ; cd -: swap cwd and prev_dir
    cmp byte [prev_dir], 0
    je .cd_done              ; no previous dir
    ; Copy prev_dir to tmp_buf (target)
    lea rsi, [prev_dir]
    lea rdi, [path_buf]
    xor ecx, ecx
.cd_dash_cp:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .cd_dash_ready
    inc rcx
    jmp .cd_dash_cp
.cd_dash_ready:
    lea rdi, [path_buf]     ; target dir (cwd_changed then saves prev_dir)
    mov byte [cd_dash_print], 1
.cd_dir:
    call chdir_logical
    test rax, rax
    jns .cd_ok
    ; Error
    mov byte [cd_dash_print], 0
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_cd]
    mov rdx, err_cd_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
    jmp .cd_done
.cd_ok:
    call cwd_changed
    call add_dir_history
    mov qword [last_status], 0
    cmp byte [cd_dash_print], 0
    je .cd_done
    mov byte [cd_dash_print], 0
    lea rdi, [cwd_buf]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [cwd_buf]
    syscall
    call write_nl
.cd_done:
    mov rax, 1
    pop r12
    pop rbx
    ret

.bi_exit:
    ; exit N: exit with N (it always used the last status).
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .bi_exit_status
    call parse_int
    and eax, 0xff
    mov [last_status], rax
.bi_exit_status:
    ; Same gate as .eof: don't run the atomic rename dance + history
    ; flush when nothing could have been changed. `bare -c "exit"` was
    ; spending 93% of its runtime in two rename(2) calls for an idle
    ; .barerc round-trip.
    cmp qword [is_tty], 0
    je .bi_exit_now
    call save_config
    call save_history
    call restore_termios
.bi_exit_now:
    mov rdi, [last_status]
    mov rax, SYS_EXIT
    syscall

.bi_pwd:
    lea rdi, [cwd_buf]                   ; logical, like bash's pwd
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [cwd_buf]
    syscall
    call write_nl
    mov qword [last_status], 0
    mov rax, 1
    pop r12
    pop rbx
    ret

.bi_export:
    ; export VAR=VALUE
    mov rdi, [r12 + 8]       ; arg1
    test rdi, rdi
    jz .export_no_arg
    ; Find '=' in the argument
    mov rsi, rdi
.export_find_eq:
    cmp byte [rsi], 0
    je .export_invalid
    cmp byte [rsi], '='
    je .export_do
    inc rsi
    jmp .export_find_eq
.export_do:
    ; rdi = "VAR=VALUE", this is the full string to add
    call env_set_entry
    mov qword [last_status], 0
    jmp .export_done
.export_no_arg:
    ; Just "export" with no args: print all env vars
    xor ecx, ecx
.export_print_loop:
    cmp rcx, [env_count]
    jge .export_done
    push rcx
    mov rsi, [env_array + rcx*8]
    test rsi, rsi
    jz .export_print_next
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [env_array + rcx*8]
    syscall
    call write_nl
.export_print_next:
    pop rcx
    inc rcx
    jmp .export_print_loop
.export_invalid:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_export]
    mov rdx, err_export_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
.export_done:
    mov rax, 1
    pop r12
    pop rbx
    ret

.bi_unset:
    ; unset VAR
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .unset_done
    call env_remove_entry
    mov qword [last_status], 0
.unset_done:
    mov rax, 1
    pop r12
    pop rbx
    ret

.bi_history:
    ; Print all history entries with line numbers
    xor ecx, ecx
.hist_print_loop:
    cmp rcx, [hist_count]
    jge .hist_print_done
    push rcx
    ; Print line number
    mov rax, rcx
    inc rax                 ; 1-based
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    ; Print space
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [space_char]
    mov rdx, 1
    syscall
    ; Print history line
    mov rcx, [rsp]
    mov rsi, [hist_lines + rcx*8]
    test rsi, rsi
    jz .hist_skip_entry
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [hist_lines + rcx*8]
    syscall
.hist_skip_entry:
    ; Print newline
    call write_nl
    pop rcx
    inc rcx
    jmp .hist_print_loop
.hist_print_done:
    mov qword [last_status], 0
    mov rax, 1
    pop r12
    pop rbx
    ret

.bi_pushd:
    mov rdi, r12
    call handle_pushd
    mov rax, 1
    pop r12
    pop rbx
    ret

.bi_popd:
    mov rdi, r12
    call handle_popd
    mov rax, 1
    pop r12
    pop rbx
    ret

; ──────────────────────────────────────────────────────────────────────
; exec — replace bare's process image with COMMAND. No fork; bare is
; gone on success. POSIX exec semantics. Issue isene/bare#9.
; ──────────────────────────────────────────────────────────────────────
.bi_exec:
    ; argv[1] is the program. Without it, just print usage and return.
    ; (POSIX `exec` with no args applies pending redirections to the
    ; current shell — we don't support pipeline-rewrite redirections
    ; in builtins yet, so usage is the safe response.)
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .bi_exec_usage

    ; If argv[1] contains '/', use it as-is. Otherwise resolve via
    ; find_in_path, which writes the full path to exec_path on hit.
    mov rsi, rdi
.bi_exec_check_slash:
    mov al, [rsi]
    test al, al
    jz .bi_exec_search
    cmp al, '/'
    je .bi_exec_do
    inc rsi
    jmp .bi_exec_check_slash

.bi_exec_search:
    ; rdi still = argv[1]; find_in_path consults env_array's PATH.
    call find_in_path
    test rax, rax
    jz .bi_exec_notfound
    lea rdi, [exec_path]

.bi_exec_do:
    ; The shell ignores SIGINT, SIGTSTP and more, and an ignored signal
    ; stays ignored across exec: after `exec cat`, Ctrl-C did nothing.
    ; Save the config first, as exit does.
    push rdi
    call save_config
    call restore_child_signals
    pop rdi
    ; argv for the new program starts at argv[1] (POSIX: the new
    ; program's argv[0] is the program name as the user typed it).
    ; argv array is already NUL-terminated by the parser.
    lea rsi, [r12 + 8]
    lea rdx, [env_array]
    mov rax, SYS_EXECVE
    syscall
    call setup_signals       ; still here: the shell ignores them again
    ; If we get here, exec failed even though the file existed (e.g.
    ; ENOEXEC because the file is a script without a recognised
    ; shebang, or EACCES because the file is not executable). Fall
    ; through to the not-found path so the user sees the message.

.bi_exec_notfound:
    ; Two-segment write: prefix + the bad argv[1] + suffix.
    mov rax, SYS_WRITE
    mov edi, 2
    lea rsi, [exec_notfound_pre]
    mov edx, exec_notfound_pre_len
    syscall
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .bi_exec_skip_name
    ; Compute the length of argv[1] (it's NUL-terminated).
    xor ecx, ecx
.bi_exec_strlen:
    cmp byte [rdi + rcx], 0
    je .bi_exec_strlen_done
    inc rcx
    jmp .bi_exec_strlen
.bi_exec_strlen_done:
    mov rax, SYS_WRITE
    mov esi, edi                  ; clobber: edi has the path; copy to rsi
    mov rsi, rdi
    mov edi, 2
    mov rdx, rcx
    syscall
.bi_exec_skip_name:
    mov rax, SYS_WRITE
    mov edi, 2
    lea rsi, [exec_notfound_suf]
    mov edx, exec_notfound_suf_len
    syscall
    mov rax, 1                    ; handled (don't try to exec normally)
    pop r12
    pop rbx
    ret

.bi_exec_usage:
    mov rax, SYS_WRITE
    mov edi, 2
    lea rsi, [exec_usage_msg]
    mov edx, exec_usage_len
    syscall
    mov rax, 1
    pop r12
    pop rbx
    ret

.bi_colon:
    ; Table-driven colon command dispatch
    lea rbx, [colon_dispatch_table]
.cc_loop:
    mov rsi, [rbx]           ; string pointer
    test rsi, rsi
    jz .cc_not_found          ; sentinel reached
    mov rdi, [r12]            ; command name
    call strcmp
    test rax, rax
    jnz .cc_next
    ; Match found: call handler with rdi = argv array
    mov rdi, r12
    call [rbx + 8]
    jmp .cc_done
.cc_next:
    add rbx, 16              ; next table entry
    jmp .cc_loop
.cc_not_found:
    ; Try plugin: check ~/.bare/plugins/<cmd_without_colon>
    mov rdi, [r12]           ; ":something"
    inc rdi                  ; skip ':'
    call try_run_plugin
    test rax, rax
    jnz .cc_done             ; plugin handled it

    ; Unknown colon command
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.cc_unknown]
    mov rdx, .cc_unknown_len
    syscall
    call log_write_buf
    mov rdi, [r12]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 2
    mov rsi, [r12]
    syscall
    call log_write_buf
    call write_nl
    mov qword [last_status], 1

.cc_done:
    mov rax, 1
    pop r12
    pop rbx
    ret

.cc_unknown: db "bare: unknown command: "
.cc_unknown_len equ $ - .cc_unknown

; ══════════════════════════════════════════════════════════════════════
; Environment management (custom env_array)
; ══════════════════════════════════════════════════════════════════════

; Initialize env_array by copying pointers from envp
init_env_array:
    push rbx
    push r12
    cmp qword [env_inited], 1
    je .iea_done

    mov rbx, [envp]
    xor r12d, r12d             ; count
.iea_loop:
    mov rax, [rbx]
    test rax, rax
    jz .iea_end
    cmp r12, MAX_ENV_ENTRIES - 2
    jge .iea_end
    mov [env_array + r12*8], rax
    inc r12
    add rbx, 8
    jmp .iea_loop
.iea_end:
    mov qword [env_array + r12*8], 0  ; null terminate
    mov [env_count], r12
    mov qword [env_storage_pos], 0
    mov qword [env_inited], 1
.iea_done:
    pop r12
    pop rbx
    ret

; env_storage_pack — moves the live entries of env_storage (those that
; env_array points at) to its front, through env_pack_buf, and frees the
; rest. Entries from the startup environment live elsewhere and stay.
env_storage_pack:
    push rbx
    push r12
    xor ebx, ebx                   ; index into env_array
    xor r12d, r12d                 ; bytes packed
.esp_entry:
    cmp rbx, [env_count]
    jae .esp_copy_back
    mov rsi, [env_array + rbx*8]
    lea rax, [env_storage]
    cmp rsi, rax
    jb .esp_next
    lea rax, [env_storage + MAX_ENV_STORAGE]
    cmp rsi, rax
    jae .esp_next
    lea rax, [env_storage + r12]   ; where it will live
    mov [env_array + rbx*8], rax
    lea rdi, [env_pack_buf + r12]
.esp_copy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    inc r12
    test al, al
    jnz .esp_copy
.esp_next:
    inc rbx
    jmp .esp_entry
.esp_copy_back:
    lea rsi, [env_pack_buf]
    lea rdi, [env_storage]
    mov rcx, r12
    rep movsb
    mov [env_storage_pos], r12
    pop r12
    pop rbx
    ret

; cwd_changed — after a successful chdir: OLDPWD = the old directory,
; update cwd_buf, PWD = the new one. Child programs saw a stale PWD.
cwd_changed:
    cmp byte [cwd_buf], 0
    je .cc_new
    lea rdi, [prev_dir]                  ; cd - comes back here, whatever
    lea rsi, [cwd_buf]                   ; moved us (autocd skipped it)
    call strcpy_rsi_rdi
    lea rdi, [pwd_env_buf]
    lea rsi, [cwd_changed_old]
    call strcpy_rsi_rdi
    lea rsi, [cwd_buf]
    call strcpy_rsi_rdi
    lea rdi, [pwd_env_buf]
    call env_set_entry
.cc_new:
    cmp byte [lcd_ok], 0
    je .cc_physical
    mov byte [lcd_ok], 0
    lea rdi, [cwd_buf]
    lea rsi, [lcd_buf]
    call strcpy_rsi_rdi                  ; the path chdir_logical used
    jmp .cc_env
.cc_physical:
    call update_cwd
.cc_env:
    lea rdi, [pwd_env_buf]
    lea rsi, [cwd_changed_new]
    call strcpy_rsi_rdi
    lea rsi, [cwd_buf]
    call strcpy_rsi_rdi
    lea rdi, [pwd_env_buf]
    call env_set_entry
    ret

; Add or replace an environment entry
; rdi = "VAR=VALUE" string (null-terminated)
env_set_entry:
    push rbx
    push r12
    push r13
    push r14

    mov r12, rdi             ; save entry string

    ; Find '=' to determine var name length
    mov rsi, rdi
    xor ecx, ecx
.ese_find_eq:
    cmp byte [rsi + rcx], '='
    je .ese_found_eq
    cmp byte [rsi + rcx], 0
    je .ese_done             ; no = found
    inc rcx
    jmp .ese_find_eq
.ese_found_eq:
    mov r13, rcx             ; var name length (before =)

    ; Copy entry to env_storage
    mov rdi, r12
    call strlen
    mov r14, rax             ; entry length
    inc r14                  ; include null
    ; Check space. Each set copies the entry and the old copy is never
    ; reused, so a full store is usually garbage: pack it and try again.
    ; (It used to ignore the export silently.)
    mov rax, [env_storage_pos]
    add rax, r14
    cmp rax, MAX_ENV_STORAGE
    jl .ese_has_room
    call env_storage_pack
    mov rax, [env_storage_pos]
    add rax, r14
    cmp rax, MAX_ENV_STORAGE
    jge .ese_done            ; really full
.ese_has_room:

    lea rdi, [env_storage]
    add rdi, [env_storage_pos]
    mov rsi, r12
    mov rcx, r14
.ese_copy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .ese_copy

    lea r14, [env_storage]
    add r14, [env_storage_pos]  ; r14 = pointer to new copy
    mov rax, [env_storage_pos]
    add rax, r14
    sub rax, [env_storage_pos]
    ; Update storage pos
    mov rdi, r12
    call strlen
    inc rax
    add [env_storage_pos], rax

    ; Search for existing entry with same var name
    xor ecx, ecx
.ese_search:
    cmp rcx, [env_count]
    jge .ese_add_new
    mov rsi, [env_array + rcx*8]
    test rsi, rsi
    jz .ese_search_next
    ; Compare first r13 bytes + check for '='
    push rcx
    mov rdi, r12
    mov rbx, rsi
    mov rcx, r13
.ese_cmp:
    test rcx, rcx
    jz .ese_cmp_eq
    movzx eax, byte [rdi]
    movzx edx, byte [rbx]
    cmp al, dl
    jne .ese_no_match
    inc rdi
    inc rbx
    dec rcx
    jmp .ese_cmp
.ese_cmp_eq:
    cmp byte [rbx], '='
    jne .ese_no_match
    ; Found existing entry, replace it
    pop rcx
    mov [env_array + rcx*8], r14
    jmp .ese_done
.ese_no_match:
    pop rcx
.ese_search_next:
    inc rcx
    jmp .ese_search

.ese_add_new:
    ; Add new entry
    mov rcx, [env_count]
    cmp rcx, MAX_ENV_ENTRIES - 2
    jge .ese_done
    mov [env_array + rcx*8], r14
    inc rcx
    mov qword [env_array + rcx*8], 0  ; null terminate
    mov [env_count], rcx

.ese_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Remove an environment entry by variable name
; rdi = variable name (null-terminated)
env_remove_entry:
    push rbx
    push r12
    push r13

    mov r12, rdi
    call strlen
    mov r13, rax             ; var name length

    xor ecx, ecx
.ere_search:
    cmp rcx, [env_count]
    jge .ere_done
    mov rsi, [env_array + rcx*8]
    test rsi, rsi
    jz .ere_next
    ; Compare var name
    push rcx
    mov rdi, r12
    mov rbx, rsi
    mov rcx, r13
.ere_cmp:
    test rcx, rcx
    jz .ere_check_eq
    movzx eax, byte [rdi]
    movzx edx, byte [rbx]
    cmp al, dl
    jne .ere_no_match
    inc rdi
    inc rbx
    dec rcx
    jmp .ere_cmp
.ere_check_eq:
    cmp byte [rbx], '='
    jne .ere_no_match
    ; Found it, remove by shifting remaining entries down
    pop rcx
    mov rbx, rcx
.ere_shift:
    mov rax, rcx
    inc rax
    cmp rax, [env_count]
    jge .ere_shifted
    mov rax, [env_array + rax*8]
    mov [env_array + rcx*8], rax
    inc rcx
    jmp .ere_shift
.ere_shifted:
    dec qword [env_count]
    mov rcx, [env_count]
    mov qword [env_array + rcx*8], 0
    jmp .ere_done
.ere_no_match:
    pop rcx
.ere_next:
    inc rcx
    jmp .ere_search
.ere_done:
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Glob expansion
; After argv is parsed, check each arg for * or ? and expand
; ══════════════════════════════════════════════════════════════════════
glob_expand_argv:
    push rbx
    push r12
    push r13
    push r14
    push r15

    ; Initialize expanded argv
    mov qword [expanded_argc], 0
    mov qword [expanded_argv], 0
    mov qword [glob_buf_pos], 0

    xor r12d, r12d             ; source argv index
    xor r13d, r13d             ; dest expanded index
    mov r14, 0               ; flag: did any expansion happen?

.gea_loop:
    cmp r12, [argc]
    jge .gea_finish
    mov rsi, [argv_ptrs + r12*8]
    test rsi, rsi
    jz .gea_finish

    ; A quoted or escaped word is text: find . -name '*.txt'
    cmp byte [argv_lit + r12], 0
    jne .gea_no_glob
    ; Check if this arg contains * or ?
    push rsi
    call has_glob_chars
    pop rsi
    test rax, rax
    jz .gea_no_glob

    ; This arg needs glob expansion
    push r13
    mov rdi, rsi
    call glob_expand_single
    pop r13
    ; glob_results has matches, glob_count has count
    cmp qword [glob_count], 0
    je .gea_no_match

    ; Add all matches to expanded_argv
    mov r14, 1               ; expansion happened
    xor ecx, ecx
.gea_add_matches:
    cmp rcx, [glob_count]
    jge .gea_next
    cmp r13, MAX_GLOB_RESULTS + 6
    jge .gea_next
    mov rax, [glob_results + rcx*8]
    mov [expanded_argv + r13*8], rax
    inc r13
    inc rcx
    jmp .gea_add_matches

.gea_no_match:
    ; No matches: keep original arg
    cmp r13, MAX_GLOB_RESULTS + 6
    jge .gea_next
    mov rax, [argv_ptrs + r12*8]
    mov [expanded_argv + r13*8], rax
    inc r13
    jmp .gea_next

.gea_no_glob:
    ; No glob chars: copy arg as-is
    cmp r13, MAX_GLOB_RESULTS + 6
    jge .gea_next
    mov rax, [argv_ptrs + r12*8]
    mov [expanded_argv + r13*8], rax
    inc r13

.gea_next:
    inc r12
    jmp .gea_loop

.gea_finish:
    ; Null-terminate expanded_argv
    mov qword [expanded_argv + r13*8], 0
    mov [expanded_argc], r13

    ; If no expansion happened, signal that by leaving expanded_argv[0] as-is
    ; (we always populate it so it's always usable)

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Check if a string contains glob characters (* or ?)
; rsi = string
; Returns: rax = 1 if has glob chars, 0 if not
; ══════════════════════════════════════════════════════════════════════
; Recursive glob using BFS queue: handle ** patterns
; rdi = full pattern (e.g., "**/*.txt" or "src/**/*.rs")
; Results added to glob_results/glob_count
; ══════════════════════════════════════════════════════════════════════
glob_recursive:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi             ; save full pattern

    ; Find ** position, extract prefix dir and suffix pattern
    mov rsi, r12
.gr_find_dstar:
    cmp byte [rsi], 0
    je .gr_done
    cmp word [rsi], 0x2A2A
    je .gr_found_dstar
    inc rsi
    jmp .gr_find_dstar
.gr_found_dstar:
    mov r13, rsi             ; r13 points to **
    ; Suffix: skip ** and optional /
    lea r14, [r13 + 2]
    cmp byte [r14], '/'
    jne .gr_have_suffix
    inc r14
.gr_have_suffix:
    ; r14 = suffix pattern (e.g., "*.txt"), store in glob_path_buf+3072
    lea rdi, [glob_path_buf + 3072]
    mov rsi, r14
    call strcpy_rsi_rdi

    ; Build starting directory in glob_queue
    mov qword [glob_queue_wpos], 0
    mov qword [glob_queue_rpos], 0
    mov byte [glob_dot_implied], 0
    cmp r13, r12
    je .gr_prefix_dot
    ; Copy prefix (before **)
    lea rdi, [glob_queue]
    mov rsi, r12
    mov rcx, r13
    sub rcx, r12
    cmp byte [r12 + rcx - 1], '/'
    jne .gr_cp_pre
    dec rcx
.gr_cp_pre:
    test rcx, rcx
    jz .gr_prefix_dot
    cmp rcx, 3000                  ; paths are built below the pattern
    ja .gr_done
    xor eax, eax
.gr_cp_pre_loop:
    cmp rax, rcx
    jge .gr_cp_pre_done
    movzx edx, byte [rsi + rax]
    mov [rdi + rax], dl
    inc rax
    jmp .gr_cp_pre_loop
.gr_cp_pre_done:
    mov byte [rdi + rax], 0
    inc rax
    mov [glob_queue_wpos], rax
    jmp .gr_bfs_loop

.gr_prefix_dot:
    mov byte [glob_dot_implied], 1
    mov byte [glob_queue], '.'
    mov byte [glob_queue + 1], 0
    mov qword [glob_queue_wpos], 2

.gr_bfs_loop:
    ; Process directories from queue until empty
    mov rax, [glob_queue_rpos]
    cmp rax, [glob_queue_wpos]
    jge .gr_done

    ; Take the next folder off the queue, into its own buffer so the
    ; queue can be compacted while this folder is scanned
    lea rsi, [glob_queue + rax]
    lea rdi, [glob_cur_dir]
    call strcpy_rsi_rdi
    inc rax                  ; skip null
    add [glob_queue_rpos], rax
    lea r15, [glob_cur_dir]  ; r15 = current dir path

    ; Scan this directory
    mov rax, SYS_OPEN
    mov rdi, r15
    mov rsi, O_RDONLY | O_DIRECTORY
    xor edx, edx
    syscall
    test rax, rax
    js .gr_bfs_loop          ; can't open, skip
    mov rbx, rax             ; fd

.gr_scan:
    mov rax, SYS_GETDENTS64
    mov rdi, rbx
    lea rsi, [glob_dir_buf]
    mov rdx, 4096
    syscall
    test rax, rax
    jle .gr_close

    xor ecx, ecx
.gr_entry:
    cmp rcx, rax
    jge .gr_scan

    push rax                 ; save bytes_read
    push rcx                 ; save offset

    lea rsi, [glob_dir_buf + rcx]
    movzx edx, word [rsi + DIRENT64_D_RECLEN]
    push rdx                 ; save reclen
    lea rdi, [rsi + DIRENT64_D_NAME]
    movzx r13d, byte [rsi + DIRENT64_D_TYPE]

    ; Skip . and ..
    cmp byte [rdi], '.'
    jne .gr_not_dot
    cmp byte [rdi + 1], 0
    je .gr_skip_entry
    cmp byte [rdi + 1], '.'
    jne .gr_check_hidden
    cmp byte [rdi + 2], 0
    je .gr_skip_entry
.gr_check_hidden:
    ; Skip hidden unless pattern starts with .
    lea rsi, [glob_path_buf + 3072]
    cmp byte [rsi], '.'
    je .gr_not_dot
    jmp .gr_skip_entry
.gr_not_dot:
    push rdi                 ; save d_name

    ; Check if entry matches suffix pattern
    lea rsi, [glob_path_buf + 3072]  ; suffix pattern
    call glob_match
    test rax, rax
    jz .gr_no_file_match

    ; Match! Build full path: dir/name -> glob_buf
    cmp qword [glob_count], MAX_GLOB_RESULTS - 1
    jge .gr_no_file_match
    mov rsi, [rsp]           ; d_name
    call .gr_join
    test rax, rax
    js .gr_no_file_match
    ; Copy to glob_buf
    lea rsi, [glob_path_buf]
    mov rdi, rsi
    call strlen
    mov rcx, rax
    inc rcx                  ; include null
    mov rdx, [glob_buf_pos]
    cmp rdx, MAX_GLOB_BUF - 256
    jge .gr_no_file_match
    lea rdi, [glob_buf + rdx]
    lea rsi, [glob_path_buf]
    push rcx
    xor eax, eax
.gr_cp_result:
    cmp rax, rcx
    jge .gr_cp_result_done
    movzx r8d, byte [rsi + rax]  ; use r8 (caller-saved), NOT rbx (holds dir fd!)
    mov [rdi + rax], r8b
    inc rax
    jmp .gr_cp_result
.gr_cp_result_done:
    pop rcx
    mov rax, [glob_count]
    lea rdi, [glob_buf + rdx]
    mov [glob_results + rax*8], rdi
    inc qword [glob_count]
    add rdx, rcx
    mov [glob_buf_pos], rdx

.gr_no_file_match:
    pop rdi                  ; d_name

    ; If directory, add to BFS queue
    cmp r13d, 4              ; DT_DIR
    jne .gr_skip_entry
    ; Build subdir path: dir/name (d_name again, from the stack)
    mov rcx, [rsp + 8]      ; offset (second item on stack)
    lea rsi, [glob_dir_buf + rcx + DIRENT64_D_NAME]
    call .gr_join
    test rax, rax
    js .gr_skip_entry
    inc rax                  ; include null
    ; Room in the queue? Reuse the space of folders already scanned
    ; first. The queue used to fill up in a big tree and quietly stop
    ; going deeper, so matches went missing.
    mov rcx, [glob_queue_wpos]
    add rcx, rax
    cmp rcx, GLOB_QUEUE_MAX
    jb .gr_q_room
    push rax
    call .gr_q_compact
    pop rax
    mov rcx, [glob_queue_wpos]
    add rcx, rax
    cmp rcx, GLOB_QUEUE_MAX
    jae .gr_skip_entry       ; the folders still to scan fill it alone
.gr_q_room:
    lea rdi, [glob_queue]
    add rdi, [glob_queue_wpos]
    lea rsi, [glob_path_buf]
    push rax
    xor ecx, ecx
.gr_cp_queue:
    cmp rcx, rax
    jge .gr_cp_queue_done
    movzx edx, byte [rsi + rcx]
    mov [rdi + rcx], dl
    inc rcx
    jmp .gr_cp_queue
.gr_cp_queue_done:
    pop rax
    add [glob_queue_wpos], rax

.gr_skip_entry:
    pop rdx                  ; reclen
    pop rcx                  ; offset
    pop rax                  ; bytes_read
    add rcx, rdx
    jmp .gr_entry

.gr_close:
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    jmp .gr_bfs_loop

.gr_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; .gr_join — glob_path_buf = r15 "/" rsi, with no "./" in front when **
; had no folder before it (bash prints sub/x.txt, not ./sub/x.txt).
; rax = length, or -1 when it would reach the pattern kept at
; glob_path_buf + 3072 (a long path used to overwrite it).
.gr_join:
    push rsi
    lea rdi, [glob_path_buf]
    cmp byte [glob_dot_implied], 0
    je .grj_dir
    cmp word [r15], 0x002E           ; "."
    je .grj_name
.grj_dir:
    mov rsi, r15
    call strcpy_rsi_rdi
    mov byte [rdi], '/'
    inc rdi
.grj_name:
    pop rsi
    lea rax, [glob_path_buf + 3072 - 256]
    cmp rdi, rax
    ja .grj_long
    call strcpy_rsi_rdi
    lea rax, [glob_path_buf]
    sub rdi, rax
    mov rax, rdi
    ret
.grj_long:
    mov rax, -1
    ret

; .gr_q_compact — move the folders not yet scanned to the queue's start
.gr_q_compact:
    mov rsi, [glob_queue_rpos]
    mov rcx, [glob_queue_wpos]
    sub rcx, rsi
    mov [glob_queue_wpos], rcx
    mov qword [glob_queue_rpos], 0
    lea rdi, [glob_queue]
    lea rsi, [glob_queue + rsi]
    rep movsb                        ; forward copy, dst below src: safe
    ret

has_glob_chars:
    mov rdi, rsi
.hgc_loop:
    movzx eax, byte [rdi]
    test al, al
    jz .hgc_no
    cmp al, '*'
    je .hgc_yes
    cmp al, '?'
    je .hgc_yes
    cmp al, '['
    je .hgc_yes
    inc rdi
    jmp .hgc_loop
.hgc_yes:
    mov eax, 1
    ret
.hgc_no:
    xor eax, eax
    ret

; Expand a single glob pattern
; rdi = pattern string (may contain path like "dir/*.txt")
glob_expand_single:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi             ; save pattern
    mov qword [glob_count], 0

    ; Check for ** (recursive glob)
    mov rsi, rdi
.ges_check_dstar:
    cmp byte [rsi], 0
    je .ges_no_dstar
    cmp word [rsi], 0x2A2A   ; '**' as little-endian word
    je .ges_do_recursive
    inc rsi
    jmp .ges_check_dstar
.ges_do_recursive:
    mov rdi, r12
    call glob_recursive
    lea rdi, [glob_results]
    mov rsi, [glob_count]
    call sort_str_ptrs
    jmp .ges_done
.ges_no_dstar:

    ; Split into directory and pattern parts
    ; Find last '/' in pattern
    mov rsi, r12
    xor r13d, r13d             ; last slash position (0 = none)
    xor ecx, ecx
.ges_find_slash:
    movzx eax, byte [rsi + rcx]
    test al, al
    jz .ges_slash_done
    cmp al, '/'
    jne .ges_slash_next
    lea r13, [rcx + 1]      ; position after slash
.ges_slash_next:
    inc rcx
    jmp .ges_find_slash
.ges_slash_done:

    test r13, r13
    jz .ges_current_dir

    ; Has directory part: copy dir to glob_path_buf
    lea rdi, [glob_path_buf]
    mov rsi, r12
    mov rcx, r13
    dec rcx                  ; don't include the slash in dir for opening
    test rcx, rcx
    jz .ges_root_dir
.ges_copy_dir:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .ges_copy_dir
    mov byte [rdi], 0
    lea r14, [glob_path_buf] ; dir to open
    ; Pattern starts after the last slash
    lea r15, [r12 + r13]     ; pattern part
    jmp .ges_open_dir

.ges_root_dir:
    mov byte [glob_path_buf], '/'
    mov byte [glob_path_buf + 1], 0
    lea r14, [glob_path_buf]
    lea r15, [r12 + r13]
    jmp .ges_open_dir

.ges_current_dir:
    ; Use "." as directory
    mov byte [glob_path_buf], '.'
    mov byte [glob_path_buf + 1], 0
    lea r14, [glob_path_buf]
    mov r15, r12             ; entire pattern is the filename pattern

.ges_open_dir:
    ; Open directory
    mov rax, SYS_OPEN
    mov rdi, r14
    mov rsi, O_RDONLY | O_DIRECTORY
    xor edx, edx
    syscall
    test rax, rax
    js .ges_done
    mov rbx, rax             ; fd

.ges_read_loop:
    ; Read directory entries
    mov rax, SYS_GETDENTS64
    mov rdi, rbx
    lea rsi, [glob_dir_buf]
    mov rdx, 4096
    syscall
    test rax, rax
    jle .ges_close

    ; Process entries
    xor ecx, ecx             ; offset into buffer
.ges_entry_loop:
    cmp rcx, rax
    jge .ges_read_loop

    ; Get entry
    lea rsi, [glob_dir_buf + rcx]
    ; d_reclen at offset 16 (2 bytes)
    movzx edx, word [rsi + DIRENT64_D_RECLEN]
    ; d_name at offset 19
    lea rdi, [rsi + DIRENT64_D_NAME]

    ; Skip . and .. entries
    push rax
    push rcx
    push rdx

    ; Check if first char of pattern is not '.', and name starts with '.'
    ; If so, skip (hidden files only match if pattern starts with '.')
    cmp byte [r15], '.'
    je .ges_dot_pattern
    cmp byte [rdi], '.'
    je .ges_skip_entry
    jmp .ges_no_hide_check
.ges_dot_pattern:
    ; .* may match hidden files but never . or ..: `chmod -R .*` walked
    ; into the parent directory.
    cmp word [rdi], 0x002E         ; "."
    je .ges_skip_entry
    cmp word [rdi], 0x2E2E         ; ".." (then a NUL?)
    jne .ges_no_hide_check
    cmp byte [rdi + 2], 0
    je .ges_skip_entry

.ges_no_hide_check:
    ; Match pattern against this entry
    push rdi
    mov rsi, r15             ; pattern
    ; rdi already = entry name
    call glob_match
    pop rdi
    test rax, rax
    jz .ges_skip_entry

    ; Match found, add to results
    cmp qword [glob_count], MAX_GLOB_RESULTS - 1
    jge .ges_skip_entry
    ; Room for "dir/" + name (names are cut at 255) + NUL? It used to
    ; write past glob_buf and crash the shell on a long directory.
    mov rax, [glob_buf_pos]
    add rax, r13
    add rax, 257
    cmp rax, MAX_GLOB_BUF
    jae .ges_skip_entry

    ; Build full path if there's a directory prefix
    cmp r13, 0
    je .ges_just_name

    ; Copy "dir/" + name to glob_buf
    push rbx                 ; save fd
    push rdi                 ; save d_name pointer
    mov rcx, [glob_buf_pos]
    lea rbx, [glob_buf + rcx]
    mov rdi, rbx             ; dest = glob_buf write position
    ; Copy directory prefix
    mov rsi, r12
    mov rcx, r13
.ges_copy_prefix:
    test rcx, rcx
    jz .ges_prefix_done
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jmp .ges_copy_prefix
.ges_prefix_done:
    ; Copy entry name after prefix
    pop rsi                  ; restore d_name as source
    xor ecx, ecx
.ges_copy_prefixed_name:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .ges_prefixed_done
    inc rcx
    cmp rcx, 255
    jge .ges_prefixed_done
    jmp .ges_copy_prefixed_name
.ges_prefixed_done:
    mov byte [rdi + rcx], 0
    ; Calculate total length: prefix + name + null
    add rcx, r13
    inc rcx
    ; Record in glob_results
    mov rax, [glob_count]
    mov [glob_results + rax*8], rbx
    inc qword [glob_count]
    add rcx, [glob_buf_pos]
    mov [glob_buf_pos], rcx
    pop rbx                  ; restore fd
    jmp .ges_skip_entry

.ges_just_name:
    ; Copy just the name to glob_buf
    push rbx                 ; save fd
    mov rcx, [glob_buf_pos]
    lea rbx, [glob_buf + rcx]
    ; rdi = name pointer
    mov rsi, rdi
    mov rdi, rbx
    xor ecx, ecx
.ges_copy_name:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .ges_name_copied
    inc rcx
    cmp rcx, 255
    jge .ges_name_copied
    jmp .ges_copy_name
.ges_name_copied:
    mov byte [rdi + rcx], 0
    inc rcx
    ; Record in glob_results
    mov rax, [glob_count]
    mov [glob_results + rax*8], rbx
    inc qword [glob_count]
    add rcx, [glob_buf_pos]
    mov [glob_buf_pos], rcx
    pop rbx                  ; restore fd

.ges_skip_entry:
    pop rdx
    pop rcx
    pop rax
    add rcx, rdx
    jmp .ges_entry_loop

.ges_close:
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    ; Directory order is random: `cat part*` joined parts out of order.
    lea rdi, [glob_results]
    mov rsi, [glob_count]
    call sort_str_ptrs

.ges_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; sort_str_ptrs — rdi = array of string pointers, rsi = count. Sorts it
; by byte order (strcmp), insertion sort: the lists are short.
sort_str_ptrs:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14d, 1                    ; i
.ssp_outer:
    cmp r14, r13
    jae .ssp_done
    mov r15, [r12 + r14*8]         ; key
    mov rbx, r14                   ; j
.ssp_inner:
    test rbx, rbx
    jz .ssp_place
    mov rdi, [r12 + rbx*8 - 8]
    mov rsi, r15
    call strcmp_order              ; eax < 0, 0, > 0
    cmp eax, 0
    jle .ssp_place
    mov rax, [r12 + rbx*8 - 8]
    mov [r12 + rbx*8], rax
    dec rbx
    jmp .ssp_inner
.ssp_place:
    mov [r12 + rbx*8], r15
    inc r14
    jmp .ssp_outer
.ssp_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; strcmp_order — rdi, rsi = strings. eax = negative, 0 or positive as
; rdi sorts before, with or after rsi (unsigned bytes).
strcmp_order:
.so_loop:
    movzx eax, byte [rdi]
    movzx ecx, byte [rsi]
    cmp eax, ecx
    jne .so_diff
    test eax, eax
    jz .so_eq
    inc rdi
    inc rsi
    jmp .so_loop
.so_diff:
    sub eax, ecx
    ret
.so_eq:
    xor eax, eax
    ret

; Pattern matching for glob
; rdi = string to match (filename)
; rsi = pattern (may contain * and ?)
; Returns: rax = 1 if match, 0 if not
glob_match:
    push rbx
    push r12
    push r13

    mov r12, rdi             ; string
    mov r13, rsi             ; pattern

.gm_loop:
    movzx eax, byte [r13]
    test al, al
    jz .gm_check_end

    cmp al, '*'
    je .gm_star
    cmp al, '?'
    je .gm_question
    cmp al, '['
    je .gm_bracket

    ; Literal character
    movzx ecx, byte [r12]
    cmp al, cl
    jne .gm_fail
    inc r12
    inc r13
    jmp .gm_loop

.gm_question:
    ; Match any single character
    cmp byte [r12], 0
    je .gm_fail
    inc r12
    inc r13
    jmp .gm_loop

.gm_star:
    ; Skip consecutive stars
    inc r13
    cmp byte [r13], '*'
    je .gm_star

    ; If * is at end of pattern, match everything
    cmp byte [r13], 0
    je .gm_succeed

    ; Try matching rest of pattern at every position
.gm_star_try:
    cmp byte [r12], 0
    je .gm_fail
    ; Try matching from current position
    push r12
    push r13
    mov rdi, r12
    mov rsi, r13
    call glob_match
    pop r13
    pop r12
    test rax, rax
    jnz .gm_succeed
    inc r12
    jmp .gm_star_try

.gm_bracket:
    ; Character class [abc] or [a-z] or [!abc] (negation)
    cmp byte [r12], 0
    je .gm_fail              ; no char to match
    inc r13                  ; skip '['
    movzx ecx, byte [r12]   ; char to match
    xor ebx, ebx            ; match found flag
    xor edx, edx            ; negation flag
    cmp byte [r13], '!'
    jne .gm_br_loop
    mov edx, 1
    inc r13
.gm_br_loop:
    cmp byte [r13], 0
    je .gm_fail              ; unterminated bracket
    cmp byte [r13], ']'
    je .gm_br_done
    ; Check for range: a-z
    cmp byte [r13 + 1], '-'
    jne .gm_br_literal
    cmp byte [r13 + 2], ']'
    je .gm_br_literal        ; treat - before ] as literal
    cmp byte [r13 + 2], 0
    je .gm_br_literal
    ; Range: [r13] to [r13+2]
    movzx eax, byte [r13]
    cmp cl, al
    jl .gm_br_range_no
    movzx eax, byte [r13 + 2]
    cmp cl, al
    jg .gm_br_range_no
    mov ebx, 1              ; match
.gm_br_range_no:
    add r13, 3               ; skip x-y
    jmp .gm_br_loop
.gm_br_literal:
    cmp cl, [r13]
    jne .gm_br_next
    mov ebx, 1              ; match
.gm_br_next:
    inc r13
    jmp .gm_br_loop
.gm_br_done:
    inc r13                  ; skip ']'
    ; Apply negation
    xor ebx, edx            ; if negated, flip match
    test ebx, ebx
    jz .gm_fail
    inc r12                  ; consume matched char
    jmp .gm_loop

.gm_check_end:
    cmp byte [r12], 0
    jne .gm_fail

.gm_succeed:
    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret

.gm_fail:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Tab completion
; ══════════════════════════════════════════════════════════════════════

; Complete command names from PATH
; rdi = partial command name
tab_complete_command:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi             ; partial name
    mov rdi, r12
    call strlen
    mov r13, rax             ; prefix length

    mov qword [tab_count], 0
    mov qword [tab_buf_pos], 0

    ; Get PATH
    push r12
    push r13
    lea rdi, [env_array]     ; the live PATH, after `export PATH=...`
    call find_env_path
    pop r13
    pop r12
    test rax, rax
    jnz .tcc_have_path
    lea rax, [default_path]
.tcc_have_path:
    mov r14, rax             ; PATH value

.tcc_next_dir:
    cmp byte [r14], 0
    je .tcc_done

    ; Extract next directory from PATH
    lea rdi, [path_buf]
    mov rsi, r14
.tcc_copy_dir:
    movzx eax, byte [rsi]
    test al, al
    jz .tcc_dir_end
    cmp al, ':'
    je .tcc_dir_end
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .tcc_copy_dir
.tcc_dir_end:
    mov byte [rdi], 0
    mov r14, rsi
    cmp byte [r14], ':'
    jne .tcc_scan_dir
    inc r14

.tcc_scan_dir:
    ; Open directory
    mov rax, SYS_OPEN
    lea rdi, [path_buf]
    mov rsi, O_RDONLY | O_DIRECTORY
    xor edx, edx
    syscall
    test rax, rax
    js .tcc_next_dir
    mov r15, rax             ; fd

.tcc_read_entries:
    mov rax, SYS_GETDENTS64
    mov rdi, r15
    lea rsi, [tab_dir_buf]
    mov rdx, 4096
    syscall
    test rax, rax
    jle .tcc_close_dir

    xor ecx, ecx
.tcc_entry_loop:
    cmp rcx, rax
    jge .tcc_read_entries

    lea rsi, [tab_dir_buf + rcx]
    movzx edx, word [rsi + DIRENT64_D_RECLEN]
    lea rdi, [rsi + DIRENT64_D_NAME]

    ; Check if name starts with our prefix
    push rax
    push rcx
    push rdx
    push rdi

    ; Compare prefix
    mov rsi, r12
    mov rcx, r13
    test rcx, rcx
    jz .tcc_matches          ; empty prefix matches everything
.tcc_prefix_cmp:
    movzx eax, byte [rsi]
    movzx ebx, byte [rdi]
    cmp al, bl
    jne .tcc_no_match
    inc rsi
    inc rdi
    dec rcx
    jnz .tcc_prefix_cmp

.tcc_matches:
    ; This entry matches the prefix
    pop rdi
    cmp qword [tab_count], MAX_TAB_RESULTS - 1
    jge .tcc_skip

    ; Dedup: check if this name already exists in tab_results
    push rdi
    xor ecx, ecx
.tcc_dedup:
    cmp rcx, [tab_count]
    jge .tcc_dedup_ok
    push rcx
    push rdi
    mov rsi, [tab_results + rcx*8]
    call strcmp
    pop rdi
    pop rcx
    test rax, rax
    jz .tcc_dedup_skip        ; duplicate found, skip
    inc rcx
    jmp .tcc_dedup
.tcc_dedup_skip:
    pop rdi
    jmp .tcc_skip
.tcc_dedup_ok:
    pop rdi

    ; Copy name to tab_buf
    mov rcx, [tab_buf_pos]
    lea rbx, [tab_buf + rcx]
    mov rsi, rdi
    xor ecx, ecx
.tcc_copy_match:
    mov al, [rsi + rcx]
    mov [rbx + rcx], al
    test al, al
    jz .tcc_match_copied
    inc rcx
    cmp rcx, 255
    jge .tcc_match_copied
    jmp .tcc_copy_match
.tcc_match_copied:
    mov byte [rbx + rcx], 0
    inc rcx
    mov rax, [tab_count]
    mov [tab_results + rax*8], rbx
    mov byte [tab_types + rax], 8    ; DT_REG: a program, never a directory
    inc qword [tab_count]
    add rcx, [tab_buf_pos]
    mov [tab_buf_pos], rcx
    jmp .tcc_skip

.tcc_no_match:
    pop rdi
.tcc_skip:
    pop rdx
    pop rcx
    pop rax
    add rcx, rdx
    jmp .tcc_entry_loop

.tcc_close_dir:
    mov rax, SYS_CLOSE
    mov rdi, r15
    syscall
    jmp .tcc_next_dir

.tcc_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Sort tab_results array alphabetically (insertion sort)
; Also keeps tab_types in sync with tab_results
sort_tab_results:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, [tab_count]
    cmp r12, 2
    jl .str_done              ; 0 or 1 items, nothing to sort

    mov r13, 1                ; i = 1
.str_outer:
    cmp r13, r12
    jge .str_done

    mov r14, [tab_results + r13*8]  ; key_ptr = tab_results[i]
    movzx r15d, byte [tab_types + r13] ; key_type = tab_types[i]
    mov rbx, r13                     ; j = i

.str_inner:
    test rbx, rbx
    jz .str_insert
    ; Compare tab_results[j-1] with key (case-insensitive)
    mov rdi, [tab_results + rbx*8 - 8]
    mov rsi, r14
    call strcasecmp_sort
    test eax, eax
    jle .str_insert           ; tab_results[j-1] <= key, stop

    ; Shift tab_results[j-1] and tab_types[j-1] right
    mov rax, [tab_results + rbx*8 - 8]
    mov [tab_results + rbx*8], rax
    movzx eax, byte [tab_types + rbx - 1]
    mov byte [tab_types + rbx], al
    dec rbx
    jmp .str_inner

.str_insert:
    mov [tab_results + rbx*8], r14
    mov byte [tab_types + rbx], r15b
    inc r13
    jmp .str_outer

.str_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Case-insensitive string compare for sorting
; rdi = string a, rsi = string b
; Returns: <0 if a<b, 0 if a==b, >0 if a>b
strcasecmp_sort:
    push rbx
.scs_loop:
    movzx eax, byte [rdi]
    movzx ebx, byte [rsi]
    ; Lowercase both
    cmp al, 'A'
    jb .scs_no_lower_a
    cmp al, 'Z'
    ja .scs_no_lower_a
    add al, 32
.scs_no_lower_a:
    cmp bl, 'A'
    jb .scs_no_lower_b
    cmp bl, 'Z'
    ja .scs_no_lower_b
    add bl, 32
.scs_no_lower_b:
    cmp al, bl
    jne .scs_diff
    test al, al
    jz .scs_equal
    inc rdi
    inc rsi
    jmp .scs_loop
.scs_diff:
    movzx eax, al
    movzx ebx, bl
    sub eax, ebx
    pop rbx
    ret
.scs_equal:
    xor eax, eax
    pop rbx
    ret

; Complete filenames in current directory (or specified directory)
; rdi = partial filename (may include path prefix)
tab_complete_file:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi             ; partial name/path

    mov qword [tab_count], 0
    mov qword [tab_buf_pos], 0

    ; Check for directory prefix in the partial name
    mov rsi, r12
    xor r14d, r14d             ; last slash pos (0 = none)
    xor ecx, ecx
.tcf_find_slash:
    movzx eax, byte [rsi + rcx]
    test al, al
    jz .tcf_slash_done
    cmp al, '/'
    jne .tcf_slash_next
    lea r14, [rcx + 1]
.tcf_slash_next:
    inc rcx
    jmp .tcf_find_slash
.tcf_slash_done:

    test r14, r14
    jz .tcf_cwd

    ; Has directory prefix
    lea rdi, [path_buf]
    mov rsi, r12
    mov rcx, r14
    dec rcx
    test rcx, rcx
    jz .tcf_root
.tcf_copy_dir:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .tcf_copy_dir
    mov byte [rdi], 0
    lea r15, [r12 + r14]     ; filename prefix
    jmp .tcf_open

.tcf_root:
    mov byte [path_buf], '/'
    mov byte [path_buf + 1], 0
    lea r15, [r12 + r14]
    jmp .tcf_open

.tcf_cwd:
    mov byte [path_buf], '.'
    mov byte [path_buf + 1], 0
    mov r15, r12             ; entire input is filename prefix

.tcf_open:
    ; Get prefix length
    mov rdi, r15
    call strlen
    mov r13, rax

    ; Open directory
    mov rax, SYS_OPEN
    lea rdi, [path_buf]
    mov rsi, O_RDONLY | O_DIRECTORY
    xor edx, edx
    syscall
    test rax, rax
    js .tcf_done
    mov rbx, rax             ; fd

.tcf_read_entries:
    mov rax, SYS_GETDENTS64
    mov rdi, rbx
    lea rsi, [tab_dir_buf]
    mov rdx, 4096
    syscall
    test rax, rax
    jle .tcf_close

    xor ecx, ecx
.tcf_entry_loop:
    cmp rcx, rax
    jge .tcf_read_entries

    lea rsi, [tab_dir_buf + rcx]
    movzx edx, word [rsi + DIRENT64_D_RECLEN]
    lea rdi, [rsi + DIRENT64_D_NAME]

    push rax
    push rcx
    push rdx
    push rdi

    ; Skip . and .. (but allow .. if prefix is "..")
    cmp byte [rdi], '.'
    jne .tcf_check_prefix
    cmp byte [rdi + 1], 0
    je .tcf_no_match_f
    cmp byte [rdi + 1], '.'
    jne .tcf_check_dot_prefix
    cmp byte [rdi + 2], 0
    jne .tcf_check_dot_prefix
    ; Entry is ".." - allow it if prefix starts with ".."
    cmp byte [r15], '.'
    jne .tcf_no_match_f
    cmp byte [r15 + 1], '.'
    jne .tcf_no_match_f
    jmp .tcf_check_prefix    ; allow ".." to be matched
.tcf_check_dot_prefix:
    ; Only show dot files if prefix starts with dot
    cmp byte [r15], '.'
    jne .tcf_no_match_f

.tcf_check_prefix:
    ; Compare prefix
    mov rsi, r15
    mov rcx, r13
    test rcx, rcx
    jz .tcf_match_f
.tcf_cmp:
    movzx eax, byte [rsi]
    movzx r8d, byte [rdi]      ; do NOT clobber rbx (it holds the dir fd)
    cmp al, r8b
    jne .tcf_no_match_f
    inc rsi
    inc rdi
    dec rcx
    jnz .tcf_cmp

.tcf_match_f:
    pop rdi
    ; Save d_type from dirent (1 byte before d_name)
    movzx eax, byte [rdi - 1]
    mov [tab_saved_dtype], al
    cmp qword [tab_count], MAX_TAB_RESULTS - 1
    jge .tcf_skip_f
    ; Room for the typed directory, the name (cut at 255) and a NUL? A
    ; deep path in a full folder wrote past tab_buf and crashed bare.
    mov rax, [tab_buf_pos]
    add rax, r14
    add rax, 257
    cmp rax, TAB_BUF_SIZE
    jae .tcf_skip_f

    ; Copy name to tab_buf. Use r9 (not rbx) as the destination cursor:
    ; rbx holds the directory fd, needed for the next getdents64 call.
    mov rcx, [tab_buf_pos]
    lea r9, [tab_buf + rcx]
    ; If there's a directory prefix, include it
    test r14, r14
    jz .tcf_copy_name_only

    ; Copy dir prefix first
    push rdi
    mov rsi, r12
    mov rdi, r9
    mov rcx, r14
.tcf_copy_dir_prefix:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .tcf_copy_dir_prefix
    mov r9, rdi              ; continue from here
    pop rdi

.tcf_copy_name_only:
    mov rsi, rdi
    xor ecx, ecx
.tcf_copy_match:
    mov al, [rsi + rcx]
    mov [r9 + rcx], al
    test al, al
    jz .tcf_match_copied
    inc rcx
    cmp rcx, 255
    jge .tcf_match_copied
    jmp .tcf_copy_match
.tcf_match_copied:
    mov byte [r9 + rcx], 0
    ; Calculate total size added to tab_buf
    lea rax, [tab_buf]
    add rax, [tab_buf_pos]
    ; The entry starts at tab_buf + old tab_buf_pos
    mov rdx, [tab_buf_pos]
    lea rax, [tab_buf + rdx]
    mov rcx, [tab_count]
    mov [tab_results + rcx*8], rax
    ; Store d_type
    movzx eax, byte [tab_saved_dtype]
    mov byte [tab_types + rcx], al
    mov rdi, [tab_results + rcx*8]  ; restore entry pointer for strlen
    inc qword [tab_count]
    ; Calculate new buf_pos: find end of what we wrote
    call strlen
    inc rax
    add [tab_buf_pos], rax
    jmp .tcf_skip_f

.tcf_no_match_f:
    pop rdi
.tcf_skip_f:
    pop rdx
    pop rcx
    pop rax
    add rcx, rdx
    jmp .tcf_entry_loop

.tcf_close:
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall

.tcf_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Find longest common prefix among all tab results
; Returns: rax = length of common prefix
tab_find_common_prefix:
    push rbx
    push r12

    cmp qword [tab_count], 0
    je .tfcp_zero

    ; Start with length of first result
    mov rdi, [tab_results]
    call strlen
    mov r12, rax             ; max possible prefix length

    mov rcx, 1              ; start from second result
.tfcp_loop:
    cmp rcx, [tab_count]
    jge .tfcp_done
    push rcx
    ; Compare tab_results[0] with tab_results[rcx]
    mov rsi, [tab_results]
    mov rdi, [tab_results + rcx*8]
    xor ebx, ebx
.tfcp_cmp:
    cmp rbx, r12
    jge .tfcp_cmp_done
    movzx eax, byte [rsi + rbx]
    movzx edx, byte [rdi + rbx]
    test al, al
    jz .tfcp_cmp_done
    test dl, dl
    jz .tfcp_cmp_done
    cmp al, dl
    jne .tfcp_cmp_done
    inc rbx
    jmp .tfcp_cmp
.tfcp_cmp_done:
    cmp rbx, r12
    jge .tfcp_no_shrink
    mov r12, rbx
.tfcp_no_shrink:
    pop rcx
    inc rcx
    jmp .tfcp_loop

.tfcp_done:
    mov rax, r12
    pop r12
    pop rbx
    ret

.tfcp_zero:
    xor eax, eax
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Search PATH for a command
; rdi = command name
; Returns: rax = 1 if found (path in exec_path), 0 if not
; ══════════════════════════════════════════════════════════════════════
find_in_path:
    push rbx
    push r12
    push r13
    mov r12, rdi             ; command name

    ; Find PATH in environment. Use env_array (the mutable copy that
    ; reflects `export PATH=...` and any other in-shell env changes)
    ; rather than envp (the immutable kernel-passed env). Children
    ; receive env_array via execve, so this keeps lookup consistent
    ; with what children see.
    lea rdi, [env_array]
    call find_env_path
    test rax, rax
    jnz .fip_search
    lea rax, [default_path]
.fip_search:
    mov r13, rax             ; PATH value

.fip_next_dir:
    cmp byte [r13], 0
    je .fip_notfound

    ; Copy dir to exec_path
    lea rdi, [exec_path]
    mov rsi, r13
.fip_copy_dir:
    mov al, [rsi]
    test al, al
    jz .fip_dir_done
    cmp al, ':'
    je .fip_dir_done
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .fip_copy_dir
.fip_dir_done:
    ; Advance r13 past this dir
    mov r13, rsi
    cmp byte [r13], ':'
    jne .fip_add_slash
    inc r13
.fip_add_slash:
    mov byte [rdi], '/'
    inc rdi
    ; Append command name
    mov rsi, r12
.fip_copy_cmd:
    mov al, [rsi]
    test al, al
    jz .fip_copy_done
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .fip_copy_cmd
.fip_copy_done:
    mov byte [rdi], 0

    ; Check if path is executable. access(X_OK) is the right test:
    ; stat() would also accept a non-executable file (e.g. a stale
    ; wrapper script with the execute bit cleared) and bare would then
    ; appear to "find" the command, fail at execve, and report "command
    ; not found" without trying the next PATH entry.
    mov rax, SYS_ACCESS
    lea rdi, [exec_path]
    mov rsi, X_OK
    syscall
    test rax, rax
    jns .fip_found

    jmp .fip_next_dir

.fip_found:
    mov rax, 1
    pop r13
    pop r12
    pop rbx
    ret

.fip_notfound:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Environment helpers
; ══════════════════════════════════════════════════════════════════════

; Find HOME= in envp, return pointer to value (after =)
find_env_home:
    push rbx
    mov rbx, rdi             ; envp array
.feh_loop:
    mov rdi, [rbx]
    test rdi, rdi
    jz .feh_notfound
    cmp dword [rdi], 'HOME'
    jne .feh_next
    cmp byte [rdi+4], '='
    jne .feh_next
    lea rax, [rdi+5]
    pop rbx
    ret
.feh_next:
    add rbx, 8
    jmp .feh_loop
.feh_notfound:
    xor eax, eax
    pop rbx
    ret

; Find PATH= in envp, return pointer to value
find_env_path:
    push rbx
    mov rbx, rdi
.fep_loop:
    mov rdi, [rbx]
    test rdi, rdi
    jz .fep_notfound
    cmp dword [rdi], 'PATH'
    jne .fep_next
    cmp byte [rdi+4], '='
    jne .fep_next
    lea rax, [rdi+5]
    pop rbx
    ret
.fep_next:
    add rbx, 8
    jmp .fep_loop
.fep_notfound:
    xor eax, eax
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; LS_COLORS — cache + lookup for tab-completion file coloring
; ══════════════════════════════════════════════════════════════════════
; Copy LS_COLORS env value into lscolors_buf at startup. Idempotent.
; No-ops if env var is unset, empty, or longer than 16 KB - 1.
lscolors_init:
    cmp qword [lscolors_inited], 0
    jne .lci_ret
    push rbx
    push r12
    mov qword [lscolors_inited], 1
    mov rbx, [envp]
.lci_loop:
    mov rdi, [rbx]
    test rdi, rdi
    jz .lci_done
    cmp dword [rdi], 'LS_C'
    jne .lci_next
    cmp dword [rdi + 4], 'OLOR'
    jne .lci_next
    cmp word [rdi + 8], 'S='
    jne .lci_next
    lea rsi, [rdi + 10]               ; value start
    mov rdi, lscolors_buf
    xor r12d, r12d
.lci_copy:
    mov al, [rsi]
    test al, al
    jz .lci_copy_done
    cmp r12, 16382
    jge .lci_copy_done
    mov [rdi + r12], al
    inc rsi
    inc r12
    jmp .lci_copy
.lci_copy_done:
    mov byte [rdi + r12], 0
    mov [lscolors_len], r12
    jmp .lci_done
.lci_next:
    add rbx, 8
    jmp .lci_loop
.lci_done:
    ; Fallback: if env didn't carry LS_COLORS (window-manager-spawned
    ; bare with no login-shell ancestry), copy the baked default. The
    ; default targets the same color scheme as the rest of CHasm.
    cmp qword [lscolors_len], 0
    jne .lci_real_done
    lea rsi, [default_ls_colors]
    mov rdi, lscolors_buf
    xor r12d, r12d
.lci_def_copy:
    mov al, [rsi]
    test al, al
    jz .lci_def_done
    cmp r12, 16382
    jge .lci_def_done
    mov [rdi + r12], al
    inc rsi
    inc r12
    jmp .lci_def_copy
.lci_def_done:
    mov byte [rdi + r12], 0
    mov [lscolors_len], r12
.lci_real_done:
    pop r12
    pop rbx
.lci_ret:
    ret

; rdi = pattern ptr, rsi = pattern length. Search lscolors_buf for an
; entry matching `<pattern>=<value>` delimited by ':' or NUL. Returns
; rax = ptr to value, rdx = value length, or rax = 0 if no match.
; Clobbers rcx, r8, r9.
lscolors_lookup:
    cmp qword [lscolors_len], 0
    je .ll_none
    mov r8, lscolors_buf              ; r8 = scan cursor
.ll_entry:
    cmp byte [r8], 0
    je .ll_none
    ; Compare pattern at r8.
    xor ecx, ecx
.ll_cmp:
    cmp rcx, rsi
    jge .ll_check_eq
    mov al, [rdi + rcx]
    cmp al, [r8 + rcx]
    jne .ll_skip
    inc rcx
    jmp .ll_cmp
.ll_check_eq:
    cmp byte [r8 + rcx], '='
    jne .ll_skip
    ; Match — value starts after '='.
    lea rax, [r8 + rsi + 1]
    mov rdx, rax
.ll_vlen:
    movzx ecx, byte [rdx]
    test cl, cl
    jz .ll_have_len
    cmp cl, ':'
    je .ll_have_len
    inc rdx
    jmp .ll_vlen
.ll_have_len:
    sub rdx, rax
    ret
.ll_skip:
    ; Advance r8 to the next ':' or NUL, then past the ':'.
.ll_skip_loop:
    movzx ecx, byte [r8]
    test cl, cl
    jz .ll_none
    cmp cl, ':'
    je .ll_skip_past
    inc r8
    jmp .ll_skip_loop
.ll_skip_past:
    inc r8
    jmp .ll_entry
.ll_none:
    xor eax, eax
    xor edx, edx
    ret

; rdi = filename, sil (sil = low byte of rsi) = d_type. Returns the
; LS_COLORS value bytes (rax = ptr, rdx = len) for this entry, or
; (0, 0) if no match. Order: type code first (di/ln/ex), then suffix
; matches (`*pattern`). Caller writes "\033[" + value + "m" around
; the filename and "\033[0m" after.
;
; sil  d_type meaning   LS_COLORS key probed
; ────────────────────────────────────────────
;  4   DT_DIR             "di"
;  10  DT_LNK             "ln"
;  6   DT_BLK             "bd"
;  2   DT_CHR             "cd"
;  12  DT_SOCK            "so"
;  1   DT_FIFO            "pi"
; everything else (incl. DT_REG=8 / DT_UNKNOWN=0) → suffix-match only
lscolors_color_for_entry:
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13b, sil
    cmp r13b, 4
    je .lcfe_di
    cmp r13b, 10
    je .lcfe_ln
    cmp r13b, 6
    je .lcfe_bd
    cmp r13b, 2
    je .lcfe_cd
    cmp r13b, 12
    je .lcfe_so
    cmp r13b, 1
    je .lcfe_pi
    jmp .lcfe_suffix
.lcfe_di:
    lea rdi, [.lcfe_k_di]
    mov rsi, 2
    call lscolors_lookup
    test rax, rax
    jnz .lcfe_done
    jmp .lcfe_suffix
.lcfe_ln:
    lea rdi, [.lcfe_k_ln]
    mov rsi, 2
    call lscolors_lookup
    test rax, rax
    jnz .lcfe_done
    jmp .lcfe_suffix
.lcfe_bd:
    lea rdi, [.lcfe_k_bd]
    mov rsi, 2
    call lscolors_lookup
    test rax, rax
    jnz .lcfe_done
    jmp .lcfe_suffix
.lcfe_cd:
    lea rdi, [.lcfe_k_cd]
    mov rsi, 2
    call lscolors_lookup
    test rax, rax
    jnz .lcfe_done
    jmp .lcfe_suffix
.lcfe_so:
    lea rdi, [.lcfe_k_so]
    mov rsi, 2
    call lscolors_lookup
    test rax, rax
    jnz .lcfe_done
    jmp .lcfe_suffix
.lcfe_pi:
    lea rdi, [.lcfe_k_pi]
    mov rsi, 2
    call lscolors_lookup
    test rax, rax
    jnz .lcfe_done
    jmp .lcfe_suffix

.lcfe_suffix:
    ; Walk lscolors_buf for entries beginning with '*'. For each such
    ; entry, compare its tail (skipping the '*') against the filename
    ; tail. Return the first hit. We scan the value-part of LS_COLORS
    ; in raw form, so r8 walks one entry at a time.
    cmp qword [lscolors_len], 0
    je .lcfe_none
    mov r8, lscolors_buf
.lcfe_sx_entry:
    cmp byte [r8], 0
    je .lcfe_none
    cmp byte [r8], '*'
    jne .lcfe_sx_skip
    ; Find '=' to delimit pattern.
    mov rax, r8
    inc rax
.lcfe_sx_eq:
    movzx ecx, byte [rax]
    test cl, cl
    jz .lcfe_none
    cmp cl, '='
    je .lcfe_sx_have_eq
    inc rax
    jmp .lcfe_sx_eq
.lcfe_sx_have_eq:
    ; Pattern is r8+1 .. rax-1 (length = rax - r8 - 1). Filename tail
    ; must equal pattern. Compute filename length, compare tails.
    mov rbx, rax                      ; rbx = '=' position
    sub rax, r8
    sub rax, 1                        ; rax = pattern length
    push rbx
    mov rdi, r12
    call strlen
    pop rbx
    mov rcx, rax                      ; rcx = filename length
    ; Pattern length is now in (rbx - r8 - 1); recompute
    mov rax, rbx
    sub rax, r8
    dec rax                           ; rax = pattern length
    cmp rax, rcx
    jg .lcfe_sx_skip                  ; pattern longer than filename
    ; Compare filename[len-pat_len..len] vs pattern[0..pat_len]
    mov rdx, r12
    add rdx, rcx
    sub rdx, rax                      ; rdx = filename tail start
    lea rdi, [r8 + 1]                 ; pattern start
    xor ecx, ecx
.lcfe_sx_cmp:
    cmp rcx, rax
    jge .lcfe_sx_match
    mov sil, [rdi + rcx]
    cmp sil, [rdx + rcx]
    jne .lcfe_sx_skip
    inc rcx
    jmp .lcfe_sx_cmp
.lcfe_sx_match:
    ; rax = pattern length, value at rbx+1 .. next ':'/NUL
    lea rax, [rbx + 1]
    mov rdx, rax
.lcfe_sx_vlen:
    movzx ecx, byte [rdx]
    test cl, cl
    jz .lcfe_sx_done
    cmp cl, ':'
    je .lcfe_sx_done
    inc rdx
    jmp .lcfe_sx_vlen
.lcfe_sx_done:
    sub rdx, rax
    pop r13
    pop r12
    pop rbx
    ret
.lcfe_sx_skip:
.lcfe_sx_skip_loop:
    movzx ecx, byte [r8]
    test cl, cl
    jz .lcfe_none
    cmp cl, ':'
    je .lcfe_sx_skip_past
    inc r8
    jmp .lcfe_sx_skip_loop
.lcfe_sx_skip_past:
    inc r8
    jmp .lcfe_sx_entry

.lcfe_none:
    xor eax, eax
    xor edx, edx
.lcfe_done:
    pop r13
    pop r12
    pop rbx
    ret

.lcfe_k_di: db "di"
.lcfe_k_ln: db "ln"
.lcfe_k_bd: db "bd"
.lcfe_k_cd: db "cd"
.lcfe_k_so: db "so"
.lcfe_k_pi: db "pi"

; ══════════════════════════════════════════════════════════════════════
; Terminal / termios
; ══════════════════════════════════════════════════════════════════════
save_termios:
    cmp qword [is_tty], 0
    je .st_ret
    mov rax, SYS_IOCTL
    xor edi, edi
    mov esi, TCGETS
    lea rdx, [orig_termios]
    syscall
.st_ret:
    ret

restore_termios:
    cmp qword [is_tty], 0
    je .rt_ret
    mov rax, SYS_IOCTL
    xor edi, edi
    mov esi, TCSETSW
    lea rdx, [orig_termios]
    syscall
.rt_ret:
    ret

; Call after child process exit to restore terminal state
; before re-enabling raw mode
post_child_restore:
    cmp qword [is_tty], 0
    je .pcr_ret
    ; Re-read current termios (child may have changed terminal state)
    call save_termios
    ; Reset application cursor keys mode (SSH/tmux may set DECCKM)
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [reset_ckm_seq]
    mov rdx, 5
    syscall
.pcr_ret:
    ret

reset_ckm_seq: db 27, "[?1l"    ; Reset DECCKM (normal cursor keys)

enable_raw_mode:
    cmp qword [is_tty], 0
    je .erm_ret
    ; Copy orig to raw
    lea rsi, [orig_termios]
    lea rdi, [raw_termios]
    mov rcx, 60
    rep movsb
    ; Clear ICANON and ECHO in c_lflag (offset 12 in termios)
    mov eax, [raw_termios + 12]
    and eax, ~(ICANON | ECHO | ISIG)  ; raw: no canon, no echo, no signals
    mov [raw_termios + 12], eax
    ; Set VMIN=1, VTIME=0
    mov byte [raw_termios + 17 + VMIN], 1
    mov byte [raw_termios + 17 + VTIME], 0
    ; Apply
    mov rax, SYS_IOCTL
    xor edi, edi
    mov esi, TCSETSW
    lea rdx, [raw_termios]
    syscall
.erm_ret:
    ret

; Enable cooked mode with ISIG for child process execution
; Takes orig_termios and ensures ICANON, ECHO, ISIG are set
enable_cooked_mode:
    cmp qword [is_tty], 0
    je .ecm_ret
    ; Copy orig_termios to raw_termios as temp
    lea rsi, [orig_termios]
    lea rdi, [raw_termios]
    mov rcx, 60
    rep movsb
    ; Ensure ICANON, ECHO, ISIG are set; clear ECHOCTL so the kernel
    ; does not echo Ctrl+C / Ctrl+\ etc. as ^C / ^\ before the next prompt.
    mov eax, [raw_termios + 12]
    or eax, (ICANON | ECHO | ISIG)
    and eax, ~ECHOCTL
    mov [raw_termios + 12], eax
    ; Apply
    mov rax, SYS_IOCTL
    xor edi, edi
    mov esi, TCSETSW
    lea rdx, [raw_termios]
    syscall
.ecm_ret:
    ret

; ══════════════════════════════════════════════════════════════════════
; Signal setup: ignore SIGINT in shell
; ══════════════════════════════════════════════════════════════════════
setup_signals:
    ; struct sigaction on stack (152 bytes)
    sub rsp, 160
    ; Zero it
    xor eax, eax
    mov rdi, rsp
    mov rcx, 160
    rep stosb
    ; sa_handler = SIG_IGN (1)
    mov qword [rsp], SIG_IGN
    ; Ignore SIGINT
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGINT
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    ; Ignore SIGTSTP (Ctrl-Z) in shell
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGTSTP
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    ; Ignore SIGQUIT
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGQUIT
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    ; Ignore SIGTTOU (so shell can do terminal I/O as background group)
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGTTOU
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    ; Ignore SIGTTIN
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGTTIN
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall

    ; Handle SIGWINCH (terminal resize)
    ; Zero struct again for a fresh sigaction
    xor eax, eax
    mov rdi, rsp
    mov rcx, 160
    rep stosb
    mov qword [rsp], sigwinch_handler    ; sa_handler
    mov qword [rsp + 8], SA_RESTORER     ; sa_flags
    mov qword [rsp + 16], sigwinch_restorer ; sa_restorer (offset 16 for x86_64)
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGWINCH
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall

    ; Handle SIGHUP and SIGTERM: persist config + history before exit so
    ; closing the terminal window (which delivers SIGHUP via the kernel)
    ; doesn't drop nicks/bookmarks/etc set during the session.
    xor eax, eax
    mov rdi, rsp
    mov rcx, 160
    rep stosb
    mov qword [rsp], sighup_handler
    mov qword [rsp + 8], SA_RESTORER
    mov qword [rsp + 16], sigwinch_restorer
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGHUP
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall
    mov rax, SYS_RT_SIGACTION
    mov edi, SIGTERM
    mov rsi, rsp
    xor edx, edx
    mov r10, 8
    syscall

    add rsp, 160
    ret

; SIGHUP/SIGTERM handler: best-effort save and exit. Async-signal-safety
; is dicey here (we touch the file system), but the alternative is
; losing user state.
sighup_handler:
    push rdi                 ; the signal number
    call save_config
    call save_history
    call restore_termios     ; after SIGTERM the terminal is still in use
    pop rdi
    add edi, 128             ; 128 + signal, not 0: the shell was killed
    mov rax, SYS_EXIT
    syscall

; SIGWINCH signal handler (async-signal-safe: only sets a flag)
sigwinch_handler:
    mov qword [sigwinch_flag], 1
    ret

; Signal restorer trampoline (required by kernel for sa_restorer)
sigwinch_restorer:
    mov rax, SYS_RT_SIGRETURN
    syscall

; ══════════════════════════════════════════════════════════════════════
; History management
; ══════════════════════════════════════════════════════════════════════
build_hist_path:
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .bhp_done
    ; Copy home to hist_path
    lea rdi, [hist_path]
    mov rsi, rax
    call strcpy_rsi_rdi
.bhp_suffix:
    lea rsi, [hist_suffix]
    call strcpy_rsi_rdi
.bhp_done:
    ret

add_history:
    ; Only an interactive shell keeps history: a script or -c command
    ; used to add every one of its lines.
    cmp qword [is_tty], 0
    je .ah_skip_dup
    cmp qword [script_mode], 0
    jne .ah_skip_dup
    cmp qword [cmd_flag], 0
    jne .ah_skip_dup
    ; History deduplication check
    mov rax, [config_flags]

    ; Smart dedup: skip if same as last command
    test rax, (1 << CFG_HIST_DEDUP_SMART)
    jz .ah_check_full_dedup
    mov rcx, [hist_count]
    test rcx, rcx
    jz .ah_no_dedup
    dec rcx
    mov rdi, [hist_lines + rcx*8]
    test rdi, rdi
    jz .ah_no_dedup
    lea rsi, [line_buf]
    call strcmp
    test rax, rax
    jz .ah_skip_dup           ; same as last, skip
    jmp .ah_no_dedup

.ah_check_full_dedup:
    ; Full dedup: if the new entry already exists earlier in history,
    ; REMOVE the older occurrence and fall through so the new entry is
    ; appended at the tail. This is the "move-to-front" semantic the
    ; user expects: typing `p` then later pressing Up retrieves the
    ; just-run `p`, not whatever was on top before.
    test rax, (1 << CFG_HIST_DEDUP_FULL)
    jz .ah_no_dedup
    xor ecx, ecx
.ah_full_scan:
    cmp rcx, [hist_count]
    jge .ah_no_dedup
    push rcx
    mov rdi, [hist_lines + rcx*8]
    test rdi, rdi
    jz .ah_full_next
    lea rsi, [line_buf]
    call strcmp
    test rax, rax
    jz .ah_full_remove        ; found duplicate at index rcx — remove it
.ah_full_next:
    pop rcx
    inc rcx
    jmp .ah_full_scan

.ah_full_remove:
    ; rcx is on the stack; reload into rcx as the removal index.
    pop rcx
    ; Shift hist_lines[rcx+1 .. hist_count) down one slot. Pointers
    ; (not data) move; the orphaned hist_buf bytes are overwriteable
    ; garbage from this point on. Future add_history writes append
    ; past the new tail's null terminator, which may sit at a lower
    ; hist_buf position than before — fine, since no other hist_lines
    ; entry points into the orphaned region.
    push rbx
    mov rbx, rcx
.ah_fdup_shift:
    mov rax, rbx
    inc rax
    cmp rax, [hist_count]
    jge .ah_fdup_shift_done
    mov rdi, [hist_lines + rax*8]
    mov [hist_lines + rbx*8], rdi
    inc rbx
    jmp .ah_fdup_shift
.ah_fdup_shift_done:
    pop rbx
    dec qword [hist_count]
    ; save_history's append-only path can't represent a removal —
    ; the on-disk file still has the older entry. Route the next
    ; save through hist_compact.
    mov byte [hist_dirty], 1
    ; hist_persisted may have included the removed entry. Clamp it
    ; to hist_count so save_history doesn't try to re-append entries
    ; that no longer exist in memory.
    mov rax, [hist_count]
    cmp [hist_persisted], rax
    jbe .ah_full_removed
    mov [hist_persisted], rax
.ah_full_removed:
    jmp .ah_no_dedup

.ah_skip_dup:
    ret

.ah_no_dedup:
    mov rcx, [hist_count]
    cmp rcx, MAX_HIST
    jge .ah_cap_rotate       ; cap hit: drop oldest, then add

    ; Store pointer to a copy in hist_buf
    ; Find end of hist_buf content
    mov rdi, hist_buf
    test rcx, rcx
    jz .ah_store
    ; Find end: scan past existing entries
    mov rax, rcx
    dec rax
    mov rdi, [hist_lines + rax*8]
    ; Skip to end of last entry
.ah_find_end:
    cmp byte [rdi], 0
    je .ah_found_end
    inc rdi
    jmp .ah_find_end
.ah_found_end:
    inc rdi                  ; past null terminator
    jmp .ah_store

.ah_cap_rotate:
    ; History at MAX_HIST entries — drop the oldest (slot 0), shift the
    ; rest down by one, append at the new tail. Disk file goes through
    ; hist_compact at next sync point because save_history is append-
    ; only and would otherwise re-emit duplicates.
    push rbx
    xor ebx, ebx
.ah_shift_loop:
    mov rax, rbx
    inc rax
    cmp rax, [hist_count]
    jge .ah_shift_done
    mov rdi, [hist_lines + rax*8]
    mov [hist_lines + rbx*8], rdi
    mov rbx, rax
    jmp .ah_shift_loop
.ah_shift_done:
    pop rbx
    dec qword [hist_count]
    ; Reset persisted to 0: next save_history will append the (still
    ; intact) tail of the in-memory list, but the rolled-off oldest
    ; entry stays in the on-disk file until hist_compact runs (e.g.
    ; via Ctrl-X or :exit). Acceptable: in-memory truncation is what
    ; controls suggestion-lookup cost; on-disk overflow gets compacted
    ; on the next interactive exit.
    mov rcx, [hist_count]
    mov rdi, hist_buf
    test rcx, rcx
    jz .ah_store
    mov rax, rcx
    dec rax
    mov rdi, [hist_lines + rax*8]
.ah_cap_find_end:
    cmp byte [rdi], 0
    je .ah_cap_found_end
    inc rdi
    jmp .ah_cap_find_end
.ah_cap_found_end:
    inc rdi
    ; Mark the in-memory list as needing a full disk rewrite at next
    ; sync — rolled-off oldest entries are still on disk via the
    ; append-only save_history path. hist_compact compacts them
    ; out. Triggering it from the .eof / .bi_exit save path keeps the
    ; common case (no cap hit) on the cheap append-only fast path.
    mov byte [hist_dirty], 1

.ah_store:
    ; hist_buf never reused freed space, so after 512 KB of commands the
    ; next copy ran past its end onto hist_lines and crashed the shell.
    ; Make room first: pack the live entries to the front, dropping the
    ; oldest if that is still not enough.
    push rdi
    lea rdi, [line_buf]
    call strlen
    pop rdi
    lea rdx, [rax + 1]
    lea rax, [rdi + rdx]
    cmp rax, hist_buf + HIST_BUF_SIZE
    jbe .ah_fits
    call hist_buf_make_room        ; rdi = free position, rcx = hist_count
.ah_fits:
    mov [hist_lines + rcx*8], rdi
    ; Copy line_buf to hist_buf at rdi
    lea rsi, [line_buf]
    call strcpy_rsi_rdi
    inc qword [hist_count]
    ; Append it to the file now. Saving only at exit lost the whole
    ; session on a crash, and let the last terminal to exit overwrite
    ; what the others had added.
    mov rax, [hist_count]
    mov [hist_persisted], rax
    mov rsi, [hist_lines + rax*8 - 8]
    call hist_append_disk
    ret

; hist_buf_make_room — rdx = bytes needed. Packs the live entries to the
; front of hist_buf in list order (their addresses rise with the index,
; so each copy moves down), and drops the oldest until rdx bytes fit.
; Returns rdi = first free byte, rcx = hist_count.
hist_buf_make_room:
    push rbx
    push r12
    mov r12, rdx
.hmr_again:
    lea rdi, [hist_buf]
    xor ebx, ebx
.hmr_entry:
    cmp rbx, [hist_count]
    jae .hmr_packed
    mov rsi, [hist_lines + rbx*8]
    mov [hist_lines + rbx*8], rdi
.hmr_copy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz .hmr_copy
    inc rbx
    jmp .hmr_entry
.hmr_packed:
    lea rax, [rdi + r12]
    cmp rax, hist_buf + HIST_BUF_SIZE
    jbe .hmr_done
    cmp qword [hist_count], 0
    je .hmr_done
    xor ebx, ebx                   ; drop the oldest, then pack again
.hmr_shift:
    lea rax, [rbx + 1]
    cmp rax, [hist_count]
    jae .hmr_shift_done
    mov rsi, [hist_lines + rax*8]
    mov [hist_lines + rbx*8], rsi
    inc rbx
    jmp .hmr_shift
.hmr_shift_done:
    dec qword [hist_count]
    jmp .hmr_again
.hmr_done:
    mov rcx, [hist_count]
    cmp [hist_persisted], rcx
    jbe .hmr_ret
    mov [hist_persisted], rcx
.hmr_ret:
    pop r12
    pop rbx
    ret

; hist_append_disk — rsi = one history line (NUL-terminated). Appends it
; plus a newline to the history file in one writev, so two terminals
; appending at once cannot interleave inside a line. Three syscalls.
hist_append_disk:
    cmp byte [hist_path], 0
    je .had_none                   ; no HOME: no history file
    push rbx
    push r12
    mov r12, rsi
    mov rdi, rsi
    call strlen
    mov rbx, rax
    mov rax, SYS_OPEN
    lea rdi, [hist_path]
    mov esi, O_WRONLY | O_CREAT | O_APPEND
    mov edx, 0o600
    syscall
    test eax, eax
    js .had_ret
    push rax                       ; fd
    sub rsp, 32                    ; two struct iovec
    mov [rsp], r12
    mov [rsp + 8], rbx
    lea rax, [newline]
    mov [rsp + 16], rax
    mov qword [rsp + 24], 1
    mov edi, [rsp + 32]
    mov rsi, rsp
    mov edx, 2
    mov eax, SYS_WRITEV
    syscall
    add rsp, 32
    pop rdi
    mov eax, SYS_CLOSE
    syscall
.had_ret:
    pop r12
    pop rbx
.had_none:
    ret

load_history:
    push rbx
    push r12
    push r13
    ; Read the NEWEST end of the file. Reading from the start used to
    ; stop at 512 KB / 8190 lines and keep the 1024 lines before that
    ; point, so the next save erased everything newer.
    lea rdi, [hist_buf]
    mov esi, HIST_LOAD_MAX
    call hist_read_file            ; rax = end offset, rdx = start offset
    xor ecx, ecx                   ; 0 entries BEFORE any early-out: a
                                   ; garbage rcx here once meant a huge
                                   ; hist_count and a startup segfault
    test rax, rax
    jle .lh_done
    test rdx, rdx                  ; started mid-file: the file is too big,
    jz .lh_whole                   ; so trim it at exit
    mov byte [hist_dirty], 1
.lh_whole:
    lea r13, [hist_buf + rax]      ; end of text
    lea rsi, [hist_buf + rdx]
.lh_parse:
    cmp rsi, r13
    jae .lh_done
    mov rbx, rsi                   ; line start
.lh_find_nl:
    cmp rsi, r13
    jae .lh_eol
    mov al, [rsi]
    cmp al, 10
    je .lh_eol
    test al, al                    ; a NUL ends the line, not the file:
    je .lh_eol                     ; stopping there erased what followed
    inc rsi
    jmp .lh_find_nl
.lh_eol:
    mov byte [rsi], 0              ; hist_read_file leaves room at r13
    inc rsi
    cmp rsi, rbx
    je .lh_parse
    cmp byte [rbx], 0
    je .lh_parse                   ; empty line
    cmp ecx, 8190
    jb .lh_store
    ; Pointer table full: keep the newer half and go on.
    push rsi
    push rcx
    lea rsi, [hist_lines + 4095*8]
    lea rdi, [hist_lines]
    mov ecx, 8190 - 4095
    rep movsq
    pop rcx
    pop rsi
    mov ecx, 8190 - 4095
.lh_store:
    mov [hist_lines + rcx*8], rbx
    inc ecx
    jmp .lh_parse

.lh_done:
    mov [hist_count], rcx
    ; Trim to MAX_HIST: stale .bare_history files from before the cap
    ; was introduced (or accumulated under prior larger caps) can hold
    ; thousands of entries; we want only the most recent MAX_HIST in
    ; memory. Slide the tail down to slot 0.
    cmp rcx, MAX_HIST
    jbe .lh_no_trim
    push rbx
    mov rbx, rcx
    sub rbx, MAX_HIST         ; rbx = entries to drop from the front
    xor eax, eax
.lh_trim:
    cmp rax, MAX_HIST
    jge .lh_trim_done
    mov rdi, rbx
    add rdi, rax
    mov rdi, [hist_lines + rdi*8]
    mov [hist_lines + rax*8], rdi
    inc rax
    jmp .lh_trim
.lh_trim_done:
    pop rbx
    mov rcx, MAX_HIST
    mov [hist_count], rcx
    mov byte [hist_dirty], 1       ; the file is over the cap: trim it at exit
.lh_no_trim:
    ; --- Load-time dedup pass --------------------------------------
    ; add_history dedups every NEW entry, but the file on disk may
    ; carry dupes that pre-date dedup being on, or that accumulated
    ; from a prior session with dedup off. Compact in-place per the
    ; current config so the in-memory list matches the user's
    ; expectation. If we drop any entries, set hist_dirty so the next
    ; save_history rewrites the file via hist_compact (the
    ; append-only path can't shrink the file).
    push rbx
    push r12
    mov rax, [config_flags]
    test rax, (1 << CFG_HIST_DEDUP_SMART)
    jnz .lh_smart
    test rax, (1 << CFG_HIST_DEDUP_FULL)
    jnz .lh_full
    jmp .lh_dedup_done

.lh_smart:
    ; Collapse adjacent runs of identical commands. O(N) strcmps.
    xor r10, r10                          ; write idx
    xor r11, r11                          ; read idx
.lh_sm_loop:
    cmp r11, [hist_count]
    jge .lh_sm_done
    test r10, r10
    jz .lh_sm_keep
    mov rbx, r10
    dec rbx
    mov rdi, [hist_lines + rbx*8]
    mov rsi, [hist_lines + r11*8]
    push r10
    push r11
    call strcmp
    pop r11
    pop r10
    test rax, rax
    jz .lh_sm_skip                        ; same as previous kept
.lh_sm_keep:
    mov rax, [hist_lines + r11*8]
    mov [hist_lines + r10*8], rax
    inc r10
.lh_sm_skip:
    inc r11
    jmp .lh_sm_loop
.lh_sm_done:
    cmp r10, [hist_count]
    je .lh_dedup_done
    mov [hist_count], r10
    mov byte [hist_dirty], 1
    jmp .lh_dedup_done

.lh_full:
    ; Keep only the LAST occurrence of each unique command. For each
    ; entry i, drop it if the same string appears anywhere later.
    ; O(N²) over N <= MAX_HIST (1000) ≈ 1M strcmps × ~50 ns = ~50 ms
    ; worst case at startup. Cold path; acceptable.
    xor r10, r10                          ; write idx
    xor r11, r11                          ; read idx (i)
.lh_fu_outer:
    cmp r11, [hist_count]
    jge .lh_fu_done
    lea r12, [r11 + 1]                    ; j = i+1
.lh_fu_inner:
    cmp r12, [hist_count]
    jge .lh_fu_keep
    mov rdi, [hist_lines + r11*8]
    mov rsi, [hist_lines + r12*8]
    push r10
    push r11
    push r12
    call strcmp
    pop r12
    pop r11
    pop r10
    test rax, rax
    jz .lh_fu_skip                        ; duplicate later → drop
    inc r12
    jmp .lh_fu_inner
.lh_fu_keep:
    mov rax, [hist_lines + r11*8]
    mov [hist_lines + r10*8], rax
    inc r10
.lh_fu_skip:
    inc r11
    jmp .lh_fu_outer
.lh_fu_done:
    cmp r10, [hist_count]
    je .lh_dedup_done
    mov [hist_count], r10
    mov byte [hist_dirty], 1

.lh_dedup_done:
    pop r12
    pop rbx
    ; --- /dedup ----------------------------------------------------
    mov rcx, [hist_count]
    mov [hist_persisted], rcx
    pop r13
    pop r12
    pop rbx
    ret

; hist_read_file — rdi = buffer, esi = buffer size. Reads the NEWEST
; (size - 1) bytes of the history file and NUL-terminates them. When it
; had to start mid-file it skips the partial first line.
; Returns rax = end offset of the text (0 if there is no file yet, -1 on
; any other error) and rdx = offset of the first whole line.
hist_read_file:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    lea r13, [rsi - 1]             ; room for text; one byte kept for a NUL
    xor r14d, r14d                 ; 1 = started mid-file
    cmp byte [hist_path], 0
    je .hrf_err                    ; no HOME: no history file
    mov eax, SYS_OPEN
    lea rdi, [hist_path]
    xor esi, esi
    xor edx, edx
    syscall
    test eax, eax
    jns .hrf_open
    cmp eax, -2                    ; ENOENT: no file yet, read as empty
    jne .hrf_err
    xor eax, eax
    jmp .hrf_ret
.hrf_open:
    mov ebx, eax
    mov eax, SYS_FSTAT
    mov edi, ebx
    lea rsi, [hist_stat]
    syscall
    test eax, eax
    js .hrf_err_close
    mov rax, [hist_stat + 48]      ; st_size
    cmp rax, r13
    jbe .hrf_read
    sub rax, r13                   ; only the newest r13 bytes
    mov rsi, rax
    mov eax, SYS_LSEEK
    mov edi, ebx
    xor edx, edx                   ; SEEK_SET
    syscall
    test rax, rax
    js .hrf_err_close
    mov r14d, 1
.hrf_read:
    xor r8d, r8d                   ; bytes read (r8 survives syscall)
.hrf_loop:
    cmp r8, r13
    jae .hrf_eof
    mov eax, SYS_READ
    mov edi, ebx
    lea rsi, [r12 + r8]
    mov rdx, r13
    sub rdx, r8
    syscall
    test rax, rax
    jz .hrf_eof
    js .hrf_read_err
    add r8, rax
    jmp .hrf_loop
.hrf_read_err:
    cmp rax, -4                    ; EINTR: a resize signal, read on
    je .hrf_loop
    jmp .hrf_err_close
.hrf_eof:
    mov byte [r12 + r8], 0
    mov eax, SYS_CLOSE
    mov edi, ebx
    syscall
    xor edx, edx
    test r14d, r14d
    jz .hrf_ok
.hrf_skip:
    cmp rdx, r8
    jae .hrf_ok
    cmp byte [r12 + rdx], 10
    je .hrf_skipped
    inc rdx
    jmp .hrf_skip
.hrf_skipped:
    inc rdx
.hrf_ok:
    mov rax, r8
    jmp .hrf_out
.hrf_err_close:
    mov eax, SYS_CLOSE
    mov edi, ebx
    syscall
.hrf_err:
    mov rax, -1
.hrf_ret:
    xor edx, edx
.hrf_out:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; hist_compact — rsi = a line to delete everywhere, or 0. Rewrites the
; history file from the file itself, never from this shell's memory: the
; file holds every terminal's commands, since each one appends as it
; runs. Drops the deleted line, applies history_dedup, keeps the newest
; MAX_HIST lines, writes <hist_path>.tmp.<pid> and renames it into place,
; so a crash leaves either the old file or the new one, never half.
; Called at exit when this session trimmed or deduped (hist_dirty), and
; by Ctrl-X.
hist_compact:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r15, rsi
    lea rdi, [hist_cbuf]
    mov esi, HIST_CBUF_SIZE
    call hist_read_file
    test rax, rax
    js .hc_ret                     ; unreadable: never replace it
    lea r12, [hist_cbuf + rax]     ; end of text
    lea rbx, [hist_cbuf + rdx]     ; cursor
    xor r13d, r13d                 ; lines kept
.hc_line:
    cmp rbx, r12
    jae .hc_split_done
    mov rsi, rbx
.hc_eol:
    cmp rsi, r12
    jae .hc_eol_at
    mov al, [rsi]
    cmp al, 10
    je .hc_eol_at
    test al, al
    je .hc_eol_at
    inc rsi
    jmp .hc_eol
.hc_eol_at:
    mov byte [rsi], 0              ; hist_read_file left room at r12
    cmp rsi, rbx
    je .hc_next                    ; empty line
    test r15, r15
    jz .hc_keep
    push rsi
    mov rdi, rbx
    mov rsi, r15
    call strcmp
    pop rsi
    test eax, eax
    jz .hc_next                    ; the line being deleted
.hc_keep:
    cmp r13, HIST_CLINES_MAX
    jb .hc_store
    push rsi                       ; table full: keep the newer half
    lea rsi, [hist_clines + (HIST_CLINES_MAX / 2) * 8]
    lea rdi, [hist_clines]
    mov ecx, HIST_CLINES_MAX / 2
    rep movsq
    pop rsi
    mov r13d, HIST_CLINES_MAX / 2
.hc_store:
    mov [hist_clines + r13*8], rbx
    inc r13
.hc_next:
    lea rbx, [rsi + 1]
    jmp .hc_line
.hc_split_done:
    mov rax, [config_flags]
    test rax, (1 << CFG_HIST_DEDUP_SMART)
    jnz .hc_smart
    test rax, (1 << CFG_HIST_DEDUP_FULL)
    jnz .hc_full
    jmp .hc_trim

.hc_smart:                         ; collapse runs of the same line
    xor r8d, r8d                   ; write index
    xor r9d, r9d                   ; read index
.hc_sm:
    cmp r9, r13
    jae .hc_sm_done
    test r8, r8
    jz .hc_sm_keep
    mov rdi, [hist_clines + r8*8 - 8]
    mov rsi, [hist_clines + r9*8]
    push r8
    push r9
    call strcmp
    pop r9
    pop r8
    test eax, eax
    jz .hc_sm_skip
.hc_sm_keep:
    mov rax, [hist_clines + r9*8]
    mov [hist_clines + r8*8], rax
    inc r8
.hc_sm_skip:
    inc r9
    jmp .hc_sm
.hc_sm_done:
    mov r13, r8
    jmp .hc_trim

.hc_full:                          ; keep the last occurrence of each line
    cmp r13, 4 * MAX_HIST          ; O(N^2): look at the newest 4096 only
    jbe .hc_fu_go
    mov rcx, r13
    sub rcx, 4 * MAX_HIST
    lea rsi, [hist_clines + rcx*8]
    lea rdi, [hist_clines]
    mov ecx, 4 * MAX_HIST
    rep movsq
    mov r13d, 4 * MAX_HIST
.hc_fu_go:
    xor r8d, r8d                   ; write index
    xor r9d, r9d                   ; i
.hc_fu_outer:
    cmp r9, r13
    jae .hc_fu_done
    lea r10, [r9 + 1]              ; j
.hc_fu_inner:
    cmp r10, r13
    jae .hc_fu_keep
    mov rdi, [hist_clines + r9*8]
    mov rsi, [hist_clines + r10*8]
    push r8
    push r9
    push r10
    call strcmp
    pop r10
    pop r9
    pop r8
    test eax, eax
    jz .hc_fu_skip                 ; a later copy exists
    inc r10
    jmp .hc_fu_inner
.hc_fu_keep:
    mov rax, [hist_clines + r9*8]
    mov [hist_clines + r8*8], rax
    inc r8
.hc_fu_skip:
    inc r9
    jmp .hc_fu_outer
.hc_fu_done:
    mov r13, r8

.hc_trim:
    xor r14d, r14d                 ; first line to write
    cmp r13, MAX_HIST
    jbe .hc_out
    lea r14, [r13 - MAX_HIST]
.hc_out:
    lea rdi, [hist_obuf]
.hc_out_line:
    cmp r14, r13
    jae .hc_out_done
    mov rsi, [hist_clines + r14*8]
.hc_out_copy:
    mov al, [rsi]
    test al, al
    jz .hc_out_nl
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .hc_out_copy
.hc_out_nl:
    mov byte [rdi], 10
    inc rdi
    inc r14
    jmp .hc_out_line
.hc_out_done:
    lea rax, [hist_obuf]
    sub rdi, rax
    mov r12, rdi                   ; bytes to write

    ; <hist_path>.tmp.<pid in hex>: two terminals compacting at once must
    ; not write into the same temporary file.
    lea rdi, [hist_tmp_path]
    lea rsi, [hist_path]
    call strcpy_rsi_rdi
    lea rsi, [hist_tmp_suffix]
    call strcpy_rsi_rdi
    push rdi
    mov eax, SYS_GETPID
    syscall
    pop rdi
    mov ecx, 8
.hc_pid:
    rol eax, 4
    mov edx, eax
    and edx, 0xf
    movzx edx, byte [hex_digits + rdx]
    mov [rdi], dl
    inc rdi
    dec ecx
    jnz .hc_pid
    mov byte [rdi], 0

    mov eax, SYS_OPEN
    lea rdi, [hist_tmp_path]
    mov esi, O_WRONLY | O_CREAT | O_TRUNC
    mov edx, 0o600
    syscall
    test eax, eax
    js .hc_ret
    mov ebx, eax
    xor r13d, r13d                 ; bytes written
.hc_write:
    cmp r13, r12
    jae .hc_written
    mov eax, SYS_WRITE
    mov edi, ebx
    lea rsi, [hist_obuf + r13]
    mov rdx, r12
    sub rdx, r13
    syscall
    test rax, rax
    jle .hc_write_fail
    add r13, rax
    jmp .hc_write
.hc_write_fail:
    cmp rax, -4                    ; EINTR
    je .hc_write
    mov eax, SYS_CLOSE             ; disk full or similar: keep the old file
    mov edi, ebx
    syscall
    mov eax, SYS_UNLINK
    lea rdi, [hist_tmp_path]
    syscall
    jmp .hc_ret
.hc_written:
    mov eax, SYS_CLOSE
    mov edi, ebx
    syscall
    mov eax, SYS_RENAME
    lea rdi, [hist_tmp_path]
    lea rsi, [hist_path]
    syscall
.hc_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; save_history — every command is already on disk (hist_append_disk).
; What is left at exit: if this session trimmed or deduped its list,
; compact the file so it stays small.
save_history:
    cmp byte [hist_dirty], 0
    je .sh_ret
    mov byte [hist_dirty], 0
    xor esi, esi
    call hist_compact
.sh_ret:
    ret

; ══════════════════════════════════════════════════════════════════════
; Utility functions
; ══════════════════════════════════════════════════════════════════════

; Update current working directory
update_cwd:
    mov rax, SYS_GETCWD
    lea rdi, [cwd_buf]
    mov rsi, 4096
    syscall
    ret

; chdir_logical — rdi = target, rax = the chdir result. cd keeps the path
; the user typed: a symlinked folder stays in the prompt and $PWD, and ".."
; climbs back out of it, like bash's default cd -L. The target is joined
; onto cwd_buf and "." and ".." are dropped as text. If that path fails,
; plain chdir(target) runs and cwd_changed asks the kernel (isene/bare#14).
chdir_logical:
    push rbx
    mov rbx, rdi
    mov byte [lcd_ok], 0
    call strlen
    cmp eax, 4095
    ja .cl_physical
    lea rdi, [lcd_buf]
    cmp byte [rbx], '/'
    je .cl_target
    cmp byte [cwd_buf], '/'
    jne .cl_physical                     ; no logical cwd to build on
    lea rsi, [cwd_buf]
    call strcpy_rsi_rdi                  ; rdi → the NUL
    mov byte [rdi], '/'
    inc rdi
.cl_target:
    mov rsi, rbx
    call strcpy_rsi_rdi
    ; Clean in place. rsi reads, rdi writes; rdi never passes rsi, since
    ; each written byte stands for one read byte.
    lea rsi, [lcd_buf + 1]
    lea rdi, [lcd_buf + 1]
.cl_comp:
    mov al, [rsi]
    cmp al, '/'
    jne .cl_not_slash
    inc rsi                              ; "//" → "/"
    jmp .cl_comp
.cl_not_slash:
    test al, al
    jz .cl_end
    cmp al, '.'
    jne .cl_copy
    mov al, [rsi + 1]
    test al, al
    jz .cl_dot
    cmp al, '/'
    je .cl_dot
    cmp al, '.'
    jne .cl_copy
    mov al, [rsi + 2]
    test al, al
    jz .cl_dotdot
    cmp al, '/'
    jne .cl_copy                         ; "..foo" is a name
.cl_dotdot:
    add rsi, 2                           ; ".." drops the last written name
    lea rcx, [lcd_buf + 1]
.cl_up:
    cmp rdi, rcx
    jbe .cl_comp                         ; already at "/"
    dec rdi
    cmp byte [rdi], '/'
    jne .cl_up
    jmp .cl_comp
.cl_dot:
    inc rsi                              ; "." drops out
    jmp .cl_comp
.cl_copy:
    lea rcx, [lcd_buf + 1]
    cmp rdi, rcx
    jbe .cl_copy_ch                      ; first name: "/" is already there
    mov byte [rdi], '/'
    inc rdi
.cl_copy_ch:
    mov al, [rsi]
    test al, al
    jz .cl_end
    cmp al, '/'
    je .cl_comp
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .cl_copy_ch
.cl_end:
    mov byte [rdi], 0
    mov rax, SYS_CHDIR
    lea rdi, [lcd_buf]
    syscall
    test rax, rax
    js .cl_physical
    mov byte [lcd_ok], 1
    pop rbx
    ret
.cl_physical:
    mov rax, SYS_CHDIR
    mov rdi, rbx
    syscall
    pop rbx
    ret

; ──────────────────────────────────────────────────────────────────────
; Logging — mirrors the existing stderr writes into /tmp/bare.log so
; runtime failures survive even when stderr is consumed by the parent
; terminal. Cold path; no impact on the hot prompt loop.
; ──────────────────────────────────────────────────────────────────────
log_open_bare:
    mov rax, SYS_OPEN
    lea rdi, [log_path_bare]
    mov rsi, 0x441                       ; O_WRONLY | O_CREAT | O_APPEND
    mov rdx, 0o644
    syscall
    test rax, rax
    js .lo_done
    mov [log_fd_bare], rax
.lo_done:
    ret

; rsi=buf, rdx=len. Preserves rax/rdi/rsi/rdx so callers can chain
; this immediately after a write(2) to fd 2 without reloading args.
log_write_buf:
    cmp qword [log_fd_bare], 0
    jle .lwb_done
    push rax
    push rdi
    mov rdi, [log_fd_bare]
    mov rax, SYS_WRITE
    syscall
    pop rdi
    pop rax
.lwb_done:
    ret

log_path_bare: db "/tmp/bare.log", 0

; strlen: rdi = string, returns rax = length
strlen:
    push rdi
    xor eax, eax
.sl_loop:
    cmp byte [rdi], 0
    je .sl_done
    inc rdi
    inc eax
    jmp .sl_loop
.sl_done:
    pop rdi
    ret

; strcmp: rdi, rsi = strings. Returns rax=0 if equal, nonzero if not
strcmp:
.sc_loop:
    mov al, [rdi]
    mov cl, [rsi]
    cmp al, cl
    jne .sc_neq
    test al, al
    jz .sc_eq
    inc rdi
    inc rsi
    jmp .sc_loop
.sc_eq:
    xor eax, eax
    ret
.sc_neq:
    mov eax, 1
    ret

; write_stdout: rsi = buffer, rdx = length. Writes to stdout.
; Preserves: rdi, rsi, rdx, rbx, r12-r15. Clobbers: rax, rcx, r11.
write_stdout:
    mov rax, SYS_WRITE
    mov rdi, 1
    syscall
    ret

; write_stderr: rsi = buffer, rdx = length. Writes to stderr.
; Preserves: rdi, rsi, rdx, rbx, r12-r15. Clobbers: rax, rcx, r11.
write_stderr:
    mov rax, SYS_WRITE
    mov rdi, 2
    syscall
    call log_write_buf
    ret

; write_nl: writes newline to stdout. No arguments.
; Preserves: rdi, rbx, r12-r15. Clobbers: rax, rcx, r11, rsi, rdx.
write_nl:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [newline]
    mov rdx, 1
    syscall
    ret

; write_str_stdout: writes null-terminated string from rsi to stdout.
; Preserves: rdi, rsi, rbx, r12-r15. Clobbers: rax, rcx, rdx, r11.
write_str_stdout:
    push rdi
    push rsi
    mov rdi, rsi
    call strlen
    mov rdx, rax
    pop rsi
    mov rax, SYS_WRITE
    mov rdi, 1
    syscall
    pop rdi
    ret

; strcpy_rsi_rdi: copies null-terminated string from rsi to rdi.
; Returns bytes copied (excluding null) in rax. Null terminator IS copied.
; Advances rdi and rsi past the copied content (pointing at the null).
strcpy_rsi_rdi:
    xor eax, eax
.scrd_loop:
    mov cl, [rsi]
    mov [rdi], cl
    test cl, cl
    jz .scrd_done
    inc rsi
    inc rdi
    inc eax
    jmp .scrd_loop
.scrd_done:
    ret

; skip_spaces: rsi = string, advances past spaces
skip_spaces:
.ss_loop:
    cmp byte [rsi], ' '
    je .ss_inc
    cmp byte [rsi], 9
    je .ss_inc
    ret
.ss_inc:
    inc rsi
    jmp .ss_loop

; itoa: convert rax to decimal string at rdi, returns length in rax
itoa:
    push rbx
    push rcx
    mov rbx, rdi
    xor ecx, ecx
    mov r8, 10
.itoa_div:
    xor edx, edx
    div r8
    add dl, '0'
    push rdx
    inc ecx
    test rax, rax
    jnz .itoa_div
    ; Pop digits in order
    xor eax, eax
.itoa_pop:
    pop rdx
    mov [rbx + rax], dl
    inc eax
    dec ecx
    jnz .itoa_pop
    mov byte [rbx + rax], 0
    pop rcx
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Cache all executables in PATH for syntax highlighting
; Scans each PATH directory and stores names in exe_cache
; ══════════════════════════════════════════════════════════════════════
init_exe_cache:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov qword [exe_cache_pos], 0
    mov qword [exe_cache_count], 0

    ; Get PATH from env_array, not envp — same reasoning as in
    ; find_in_path: env_array reflects user-modified PATH, envp doesn't.
    lea rdi, [env_array]
    call find_env_path
    test rax, rax
    jnz .iec_have_path
    lea rax, [default_path]
.iec_have_path:
    mov r14, rax             ; PATH string

.iec_next_dir:
    cmp byte [r14], 0
    je .iec_done

    ; Extract next directory from PATH
    lea rdi, [path_buf]
    mov rsi, r14
.iec_copy_dir:
    movzx eax, byte [rsi]
    test al, al
    jz .iec_dir_end
    cmp al, ':'
    je .iec_dir_end
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .iec_copy_dir
.iec_dir_end:
    mov byte [rdi], 0
    mov r14, rsi
    cmp byte [r14], ':'
    jne .iec_scan_dir
    inc r14

.iec_scan_dir:
    mov rax, SYS_OPEN
    lea rdi, [path_buf]
    mov rsi, O_RDONLY | O_DIRECTORY
    xor edx, edx
    syscall
    test rax, rax
    js .iec_next_dir
    mov r15, rax             ; fd

.iec_read_entries:
    mov rax, SYS_GETDENTS64
    mov rdi, r15
    lea rsi, [tab_dir_buf]
    mov rdx, 4096
    syscall
    test rax, rax
    jle .iec_close_dir

    xor r12d, r12d
.iec_entry_loop:
    cmp r12, rax
    jge .iec_read_entries

    lea rsi, [tab_dir_buf + r12]
    movzx edx, word [rsi + DIRENT64_D_RECLEN]
    lea rdi, [rsi + DIRENT64_D_NAME]

    ; Skip . and ..
    cmp byte [rdi], '.'
    jne .iec_not_dot
    cmp byte [rdi + 1], 0
    je .iec_skip
    cmp byte [rdi + 1], '.'
    jne .iec_not_dot
    cmp byte [rdi + 2], 0
    je .iec_skip
.iec_not_dot:
    ; Check buffer space
    mov rcx, [exe_cache_pos]
    cmp rcx, 64000
    jge .iec_close_dir       ; cache full

    ; Check for duplicates
    push rax
    push rdx
    push rdi
    call .iec_is_dup
    test rax, rax
    pop rdi
    pop rdx
    pop rax
    jnz .iec_skip            ; duplicate, skip

    ; Copy name to cache
    push rax
    push rdx
    mov rcx, [exe_cache_pos]
    lea r13, [exe_cache + rcx]
    mov rsi, rdi
.iec_copy_name:
    movzx ebx, byte [rsi]
    mov [r13], bl
    test bl, bl
    jz .iec_name_done
    inc rsi
    inc r13
    jmp .iec_copy_name
.iec_name_done:
    mov byte [r13], 0
    inc r13
    sub r13, exe_cache
    mov [exe_cache_pos], r13
    inc qword [exe_cache_count]
    pop rdx
    pop rax

.iec_skip:
    add r12, rdx
    jmp .iec_entry_loop

.iec_close_dir:
    push r14
    mov rax, SYS_CLOSE
    mov rdi, r15
    syscall
    pop r14
    jmp .iec_next_dir

.iec_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ; Persist the freshly-built cache so the next bare instance can
    ; skip the PATH scan entirely and start instantly.
    call save_exec_cache
    ret

; Check if name (rdi) is already in exe_cache. Returns rax=1 if dup, 0 if not.
.iec_is_dup:
    push rbx
    push rcx
    push rsi
    lea rsi, [exe_cache]
    mov rcx, [exe_cache_pos]
    test rcx, rcx
    jz .iec_dup_no
    lea rbx, [exe_cache + rcx]  ; end of cache
.iec_dup_scan:
    cmp rsi, rbx
    jge .iec_dup_no
    ; Compare rdi with rsi
    push rdi
    push rsi
.iec_dup_cmp:
    movzx eax, byte [rdi]
    movzx ecx, byte [rsi]
    cmp al, cl
    jne .iec_dup_next
    test al, al
    jz .iec_dup_yes
    inc rdi
    inc rsi
    jmp .iec_dup_cmp
.iec_dup_next:
    pop rsi
    pop rdi
    ; Advance rsi to next null
.iec_dup_skip:
    cmp byte [rsi], 0
    je .iec_dup_adv
    inc rsi
    jmp .iec_dup_skip
.iec_dup_adv:
    inc rsi                  ; skip null
    jmp .iec_dup_scan
.iec_dup_yes:
    pop rsi
    pop rdi
    pop rsi
    pop rcx
    pop rbx
    mov eax, 1
    ret
.iec_dup_no:
    pop rsi
    pop rcx
    pop rbx
    xor eax, eax
    ret

; ══════════════════════════════════════════════════════════════════════
; Persistent exe_cache: load on startup (instant), rebuild on first
; tab if missing (lazy). save_exec_cache is called from the end of
; init_exe_cache so a successful rebuild is durable.
; ══════════════════════════════════════════════════════════════════════

build_exec_cache_path:
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .becp_done
    lea rdi, [exec_cache_path]
    mov rsi, rax
    call strcpy_rsi_rdi
    lea rsi, [exec_cache_suffix]
    call strcpy_rsi_rdi
.becp_done:
    ret

; load_exec_cache: read ~/.bare_exe_cache into exe_cache.
; File format: 8-byte count + 8-byte size + raw cache bytes.
; Returns rax=1 on success, 0 if missing/invalid OR if the cache
; is stale (any PATH directory has been modified more recently than
; the cache file's mtime). Caller then falls back to init_exe_cache.
load_exec_cache:
    push rbx
    push r12
    push r13
    mov rax, SYS_OPEN
    lea rdi, [exec_cache_path]
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js .lec_fail
    mov r12, rax
    ; Capture cache mtime via fstat — used downstream for staleness.
    sub rsp, 144
    mov rax, SYS_FSTAT
    mov rdi, r12
    mov rsi, rsp
    syscall
    test rax, rax
    js .lec_fstat_fail
    mov r13, [rsp + 88]                  ; st_mtime
    add rsp, 144
    sub rsp, 16
    mov rax, SYS_READ
    mov rdi, r12
    mov rsi, rsp
    mov rdx, 16
    syscall
    cmp rax, 16
    jne .lec_close_fail
    mov rax, [rsp]
    mov rbx, [rsp + 8]
    add rsp, 16
    cmp rbx, 65000
    ja .lec_close_fail2
    mov [exe_cache_count], rax
    mov [exe_cache_pos], rbx
    mov rax, SYS_READ
    mov rdi, r12
    lea rsi, [exe_cache]
    mov rdx, rbx
    syscall
    cmp rax, rbx
    jne .lec_close_fail2
    mov rax, SYS_CLOSE
    mov rdi, r12
    syscall
    ; Cache loaded. Now check freshness vs PATH dir mtimes.
    mov rdi, r13
    call exec_cache_stale
    test rax, rax
    jnz .lec_stale
    pop r13
    pop r12
    pop rbx
    mov eax, 1
    ret
.lec_stale:
    ; Discard the loaded data so the caller falls back to a rebuild.
    mov qword [exe_cache_count], 0
    mov qword [exe_cache_pos], 0
    pop r13
    pop r12
    pop rbx
    xor eax, eax
    ret
.lec_fstat_fail:
    add rsp, 144
    mov rax, SYS_CLOSE
    mov rdi, r12
    syscall
    jmp .lec_fail
.lec_close_fail:
    add rsp, 16
.lec_close_fail2:
    mov rax, SYS_CLOSE
    mov rdi, r12
    syscall
.lec_fail:
    mov qword [exe_cache_count], 0
    mov qword [exe_cache_pos], 0
    pop r13
    pop r12
    pop rbx
    xor eax, eax
    ret

; rdi = cache file mtime (st_mtime, seconds since epoch).
; Returns rax = 1 if any directory in $PATH has been modified more
; recently than the cache (so the cache may have stale entries),
; else 0. PATH is parsed from env_array; missing or unreadable dirs
; are skipped (no false positives).
exec_cache_stale:
    push rbx
    push r12
    push r13
    push r14
    mov r13, rdi                          ; cache mtime
    lea rdi, [env_array]
    call find_env_path
    test rax, rax
    jz .ecs_fresh                         ; no PATH → can't stale
    mov r12, rax                          ; PATH cursor
    sub rsp, 4096
.ecs_dir_loop:
    ; Copy the next ':'-separated directory into stack scratch.
    mov rdi, rsp
    xor ecx, ecx
.ecs_copy:
    mov al, [r12]
    test al, al
    jz .ecs_dir_done
    cmp al, ':'
    je .ecs_dir_done
    cmp ecx, 4094
    jge .ecs_advance
    mov [rdi + rcx], al
    inc ecx
.ecs_advance:
    inc r12
    jmp .ecs_copy
.ecs_dir_done:
    mov byte [rdi + rcx], 0
    test ecx, ecx
    jz .ecs_skip
    sub rsp, 144
    mov rax, SYS_STAT
    mov rdi, rsp
    add rdi, 144                          ; path lives just above stat buf
    lea rsi, [rsp]
    syscall
    test rax, rax
    js .ecs_skip_stat
    mov r14, [rsp + 88]                   ; st_mtime
    add rsp, 144
    cmp r14, r13
    jbe .ecs_skip
    add rsp, 4096
    pop r14
    pop r13
    pop r12
    pop rbx
    mov eax, 1
    ret
.ecs_skip_stat:
    add rsp, 144
.ecs_skip:
    mov al, [r12]
    test al, al
    jz .ecs_path_done
    cmp al, ':'
    jne .ecs_dir_loop
    inc r12
    jmp .ecs_dir_loop
.ecs_path_done:
    add rsp, 4096
.ecs_fresh:
    pop r14
    pop r13
    pop r12
    pop rbx
    xor eax, eax
    ret

; save_exec_cache: best-effort write of exe_cache to disk.
save_exec_cache:
    push rbx
    push r12
    mov rax, SYS_OPEN
    lea rdi, [exec_cache_path]
    mov esi, O_WRONLY | O_CREAT | O_TRUNC
    mov edx, 0o644
    syscall
    test rax, rax
    js .sec_done
    mov r12, rax
    sub rsp, 16
    mov rax, [exe_cache_count]
    mov [rsp], rax
    mov rax, [exe_cache_pos]
    mov [rsp + 8], rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, rsp
    mov rdx, 16
    syscall
    add rsp, 16
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [exe_cache]
    mov rdx, [exe_cache_pos]
    syscall
    mov rax, SYS_CLOSE
    mov rdi, r12
    syscall
.sec_done:
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Check if a null-terminated word is a cached executable
; rdi = word to check. Returns rax=1 if found, 0 if not.
; ══════════════════════════════════════════════════════════════════════
is_exe_cached:
    push rbx
    push rcx
    push rsi
    push rdi
    lea rsi, [exe_cache]
    mov rcx, [exe_cache_pos]
    test rcx, rcx
    jz .ixc_no
    lea rbx, [exe_cache + rcx]
.ixc_scan:
    cmp rsi, rbx
    jge .ixc_no
    mov rdi, [rsp]           ; reload original word
.ixc_cmp:
    movzx eax, byte [rdi]
    movzx ecx, byte [rsi]
    cmp al, cl
    jne .ixc_next
    test al, al
    jz .ixc_yes
    inc rdi
    inc rsi
    jmp .ixc_cmp
.ixc_next:
    ; Advance rsi past current entry
.ixc_skip:
    cmp byte [rsi], 0
    je .ixc_adv
    inc rsi
    jmp .ixc_skip
.ixc_adv:
    inc rsi
    jmp .ixc_scan
.ixc_yes:
    pop rdi
    pop rsi
    pop rcx
    pop rbx
    mov eax, 1
    ret
.ixc_no:
    pop rdi
    pop rsi
    pop rcx
    pop rbx
    xor eax, eax
    ret

; ══════════════════════════════════════════════════════════════════════
; Check if a null-terminated word is a nick name
; rdi = word. Returns rax=1 if found, 0 if not.
; ══════════════════════════════════════════════════════════════════════
is_nick_name:
    push rbx
    push rcx
    push rdi
    xor ecx, ecx
.inn_loop:
    cmp rcx, [nick_count]
    jge .inn_no
    mov rsi, [nick_names + rcx*8]
    test rsi, rsi
    jz .inn_next
    mov rdi, [rsp]           ; reload word
    push rcx
    call strcmp
    pop rcx
    test rax, rax
    jz .inn_yes
.inn_next:
    inc rcx
    jmp .inn_loop
.inn_yes:
    pop rdi
    pop rcx
    pop rbx
    mov eax, 1
    ret
.inn_no:
    pop rdi
    pop rcx
    pop rbx
    xor eax, eax
    ret

; ══════════════════════════════════════════════════════════════════════
; cmd_show_info — "what is X?" inline help.
;
; Triggered when the user types a single word ending in '?' as the
; command position (`s?`, `show?`, `:nick?`, etc.). The trailing '?'
; is stripped by the caller before we're called.
;
; For each category that matches, emits one line:
;     <name> = nick: <value>
;     <name> = gnick: <value>
;     <name> = abbrev: <value>
;     <name> = bookmark: <path>
;     <name> = builtin
;     <name> = exe: <full PATH>
;
; If the name matches more than one category, all matching lines are
; printed (so the user sees, e.g., that a nick shadows a real exe).
; If nothing matches, prints "<name> = not found".
;
; rdi = NUL-terminated name with the '?' already stripped.
; Preserves nothing the caller cares about; clobbers rax/rcx/rdx/rsi/rdi.
; ══════════════════════════════════════════════════════════════════════
cmd_show_info:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi                       ; user-supplied name
    xor r13d, r13d                     ; r13 = 1 if any match found

    ; Empty name → usage hint, return.
    cmp byte [r12], 0
    je .csi_usage

    ; r14 is callee-saved AND survives SYSCALL (the kernel preserves
    ; r12-r15), so we use it as the loop index throughout. rcx would
    ; survive strcmp (we push it) but NOT the syscalls inside the
    ; write_str_stdout calls that follow a match — bare's syscall
    ; helpers don't save rcx and the SYSCALL instruction destroys it.

    ; ── Nicks ──
    xor r14d, r14d
.csi_nk_loop:
    cmp r14, [nick_count]
    jge .csi_nk_done
    mov rsi, [nick_names + r14*8]
    test rsi, rsi
    jz .csi_nk_next
    mov rdi, r12
    call strcmp
    test rax, rax
    jnz .csi_nk_next
    mov r13d, 1
    mov rsi, r12
    call write_str_stdout
    lea rsi, [.csi_eq_nick]
    call write_str_stdout
    mov rsi, [nick_values + r14*8]
    call write_str_stdout
    call write_nl
.csi_nk_next:
    inc r14
    jmp .csi_nk_loop
.csi_nk_done:

    ; ── Global nicks ──
    xor r14d, r14d
.csi_gnk_loop:
    cmp r14, [gnick_count]
    jge .csi_gnk_done
    mov rsi, [gnick_names + r14*8]
    test rsi, rsi
    jz .csi_gnk_next
    mov rdi, r12
    call strcmp
    test rax, rax
    jnz .csi_gnk_next
    mov r13d, 1
    mov rsi, r12
    call write_str_stdout
    lea rsi, [.csi_eq_gnick]
    call write_str_stdout
    mov rsi, [gnick_values + r14*8]
    call write_str_stdout
    call write_nl
.csi_gnk_next:
    inc r14
    jmp .csi_gnk_loop
.csi_gnk_done:

    ; ── Abbreviations ──
    xor r14d, r14d
.csi_ab_loop:
    cmp r14, [abbrev_count]
    jge .csi_ab_done
    mov rsi, [abbrev_names + r14*8]
    test rsi, rsi
    jz .csi_ab_next
    mov rdi, r12
    call strcmp
    test rax, rax
    jnz .csi_ab_next
    mov r13d, 1
    mov rsi, r12
    call write_str_stdout
    lea rsi, [.csi_eq_abbrev]
    call write_str_stdout
    mov rsi, [abbrev_values + r14*8]
    call write_str_stdout
    call write_nl
.csi_ab_next:
    inc r14
    jmp .csi_ab_loop
.csi_ab_done:

    ; ── Bookmarks ──
    xor r14d, r14d
.csi_bm_loop:
    cmp r14, [bm_count]
    jge .csi_bm_done
    mov rsi, [bm_names + r14*8]
    test rsi, rsi
    jz .csi_bm_next
    mov rdi, r12
    call strcmp
    test rax, rax
    jnz .csi_bm_next
    mov r13d, 1
    mov rsi, r12
    call write_str_stdout
    lea rsi, [.csi_eq_bm]
    call write_str_stdout
    mov rsi, [bm_paths + r14*8]
    call write_str_stdout
    call write_nl
.csi_bm_next:
    inc r14
    jmp .csi_bm_loop
.csi_bm_done:

    ; ── Colon-prefixed builtins. Only check when the name starts with ':'
    ;    so plain names don't accidentally match an internal handler.
    ;    colon_dispatch_table has 16-byte entries (string ptr, handler
    ;    ptr); x86-64 only supports scale factors of 1/2/4/8, so we walk
    ;    by raw byte offset in r14 instead of an index.
    cmp byte [r12], ':'
    jne .csi_blt_skip
    xor r14d, r14d                     ; byte offset into table
.csi_blt_loop:
    mov rsi, [colon_dispatch_table + r14]
    test rsi, rsi
    jz .csi_blt_skip
    mov rdi, r12
    call strcmp
    test rax, rax
    jnz .csi_blt_next
    mov r13d, 1
    mov rsi, r12
    call write_str_stdout
    lea rsi, [.csi_eq_builtin]
    call write_str_stdout
    call write_nl
    jmp .csi_blt_skip                  ; builtins are unique by name
.csi_blt_next:
    add r14, 16
    jmp .csi_blt_loop
.csi_blt_skip:

    ; ── Executable in PATH ──
    mov rdi, r12
    call find_in_path
    test eax, eax
    jz .csi_exe_done
    mov r13d, 1
    mov rsi, r12
    call write_str_stdout
    lea rsi, [.csi_eq_exe]
    call write_str_stdout
    lea rsi, [exec_path]
    call write_str_stdout
    call write_nl
.csi_exe_done:

    ; Nothing matched anywhere?
    test r13d, r13d
    jnz .csi_done
    mov rsi, r12
    call write_str_stdout
    lea rsi, [.csi_notfound]
    call write_str_stdout
    call write_nl
.csi_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.csi_usage:
    lea rsi, [.csi_usage_msg]
    call write_str_stdout
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.csi_eq_nick:    db " = nick: ", 0
.csi_eq_gnick:   db " = gnick: ", 0
.csi_eq_abbrev:  db " = abbrev: ", 0
.csi_eq_bm:      db " = bookmark: ", 0
.csi_eq_builtin: db " = builtin", 0
.csi_eq_exe:     db " = exe: ", 0
.csi_notfound:   db " = not found", 0
.csi_usage_msg:  db "Usage: NAME? shows what NAME resolves to (nick / gnick / abbrev / bookmark / builtin / exe)", 10, 0

; ══════════════════════════════════════════════════════════════════════
; Initialize default color settings
; ══════════════════════════════════════════════════════════════════════
init_default_colors:
    lea rdi, [color_settings]
    mov byte [rdi + C_USER], 2        ; green
    mov byte [rdi + C_HOST], 2        ; green
    mov byte [rdi + C_CWD], 81        ; light blue
    mov byte [rdi + C_PROMPT], 208    ; orange
    mov byte [rdi + C_CMD], 48        ; teal
    mov byte [rdi + C_NICK], 6        ; cyan
    mov byte [rdi + C_GNICK], 33      ; bright blue
    mov byte [rdi + C_PATH], 3        ; yellow
    mov byte [rdi + C_SWITCH], 6      ; cyan
    mov byte [rdi + C_BOOKMARK], 5    ; magenta
    mov byte [rdi + C_COLON], 4       ; blue
    mov byte [rdi + C_GIT], 208       ; orange
    mov byte [rdi + C_STAMP], 245     ; gray
    mov byte [rdi + C_TABSEL], 7      ; white (reverse)
    mov byte [rdi + C_TABOPT], 245    ; gray
    mov byte [rdi + C_SUGGEST], 240   ; dark gray
    mov byte [rdi + C_USER_ROOT], 196 ; red
    mov byte [rdi + C_HOST_ROOT], 196 ; red
    ; Default config flags: rprompt on, hist_dedup smart
    mov qword [config_flags], (1 << CFG_RPROMPT) | (1 << CFG_HIST_DEDUP_SMART) | (1 << CFG_AUTO_PAIR) | (1 << CFG_SHOW_TIPS) | (1 << CFG_GIT_STATUS_FORK)
    mov qword [completion_limit], 10
    mov qword [slow_cmd_threshold], 0
    ret

; ══════════════════════════════════════════════════════════════════════
; Build config file path (~/.barerc)
; ══════════════════════════════════════════════════════════════════════
build_config_path:
    push rbx
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .bcp_default
    mov rsi, rax
    lea rdi, [config_path]
    ; Copy HOME
    call strcpy_rsi_rdi
.bcp_append:
    ; Append /.barerc
    lea rsi, [config_suffix]
    call strcpy_rsi_rdi
.bcp_default:
.bcp_done:
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Initialize username from $USER
; ══════════════════════════════════════════════════════════════════════
init_username:
    push rbx
    ; Look for USER= in env_array
    xor ecx, ecx
.iu_loop:
    cmp rcx, [env_count]
    jge .iu_default
    mov rsi, [env_array + rcx*8]
    test rsi, rsi
    jz .iu_next
    ; Check if starts with "USER="
    cmp byte [rsi], 'U'
    jne .iu_next
    cmp byte [rsi+1], 'S'
    jne .iu_next
    cmp byte [rsi+2], 'E'
    jne .iu_next
    cmp byte [rsi+3], 'R'
    jne .iu_next
    cmp byte [rsi+4], '='
    jne .iu_next
    ; Found USER=, copy value
    add rsi, 5
    lea rdi, [username_buf]
    mov rcx, 62
.iu_copy:
    mov al, [rsi]
    test al, al
    jz .iu_copy_done
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jnz .iu_copy
.iu_copy_done:
    mov byte [rdi], 0
    pop rbx
    ret
.iu_next:
    inc rcx
    jmp .iu_loop
.iu_default:
    lea rdi, [username_buf]
    mov dword [rdi], 'bare'
    mov byte [rdi+4], 0
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Initialize hostname from /etc/hostname
; ══════════════════════════════════════════════════════════════════════
; Detect timezone offset by running "date +%z" and parsing output
init_timezone:
    push rbx
    push r12
    mov qword [tz_offset], 0

    ; Create pipe
    mov rax, SYS_PIPE
    lea rdi, [pipe_fds]
    syscall
    test rax, rax
    jnz .itz_done

    ; Fork
    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .itz_child
    js .itz_close

    ; Parent: read output
    mov r12, rax             ; child pid
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]  ; close write end
    syscall

    sub rsp, 16
.itz_read:
    mov rax, SYS_READ
    mov edi, [pipe_fds]
    mov rsi, rsp
    mov rdx, 10
    syscall
    cmp rax, -4              ; EINTR: tile resizes a window born into a
    je .itz_read             ; split, and SIGWINCH cuts this read short
    mov rbx, rax             ; bytes read

    ; Wait for the child BEFORE closing the read end. Ubuntu 26.04 ships
    ; the Rust date, which can send "+0200" and its newline as two writes.
    ; Closing here hands the second one a broken pipe, and date prints
    ; "date: write error: Broken pipe" into the fresh terminal.
    sub rsp, 16
    mov rdi, r12
    mov rsi, rsp
    xor edx, edx
    xor r10d, r10d
    call wait4_retry
    add rsp, 16

    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall

    ; Parse "+HHMM" or "-HHMM" from stack
    cmp rbx, 5
    jl .itz_parse_done
    movzx eax, byte [rsp]   ; sign
    mov r12, 1               ; positive
    cmp al, '-'
    jne .itz_pos
    mov r12, -1
.itz_pos:
    ; Parse HH
    movzx eax, byte [rsp + 1]
    sub al, '0'
    imul eax, 10
    movzx ecx, byte [rsp + 2]
    sub cl, '0'
    add eax, ecx
    imul eax, 3600           ; hours to seconds
    mov rbx, rax
    ; Parse MM
    movzx eax, byte [rsp + 3]
    sub al, '0'
    imul eax, 10
    movzx ecx, byte [rsp + 4]
    sub cl, '0'
    add eax, ecx
    imul eax, 60             ; minutes to seconds
    add rbx, rax
    imul rbx, r12            ; apply sign
    mov [tz_offset], rbx
.itz_parse_done:
    add rsp, 16
.itz_done:
    pop r12
    pop rbx
    ret

.itz_close:
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall
    jmp .itz_done

.itz_child:
    ; Close read end
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall
    ; Dup write end to stdout
    mov rax, SYS_DUP2
    mov edi, [pipe_fds + 4]
    mov esi, 1
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall
    ; exec date +%z
    sub rsp, 32
    lea rax, [.itz_date]
    mov [rsp], rax
    lea rax, [.itz_fmt]
    mov [rsp + 8], rax
    mov qword [rsp + 16], 0
    mov rdi, [rsp]
    mov rsi, rsp
    mov rdx, [envp]
    mov rax, SYS_EXECVE
    syscall
    mov rdi, 1
    mov rax, SYS_EXIT
    syscall
.itz_date: db "/usr/bin/date", 0
.itz_fmt: db "+%z", 0

init_hostname:
    push rbx
    mov rax, SYS_OPEN
    lea rdi, [etc_hostname]
    xor esi, esi            ; O_RDONLY
    xor edx, edx
    syscall
    test rax, rax
    js .ih_default
    mov rbx, rax            ; fd
    mov rax, SYS_READ
    mov rdi, rbx
    lea rsi, [hostname_buf]
    mov rdx, 254
    syscall
    push rax
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    pop rax
    test rax, rax
    jle .ih_default
    ; Strip trailing newline
    lea rdi, [hostname_buf]
    add rdi, rax
    dec rdi
    cmp byte [rdi], 10
    jne .ih_no_strip
    mov byte [rdi], 0
    pop rbx
    ret
.ih_no_strip:
    mov byte [rdi+1], 0
    pop rbx
    ret
.ih_default:
    lea rdi, [hostname_buf]
    mov dword [rdi], 'host'
    mov byte [rdi+4], 0
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Load config from ~/.barerc
; Line format: key = value (or key.subkey = value)
; Lines starting with # are comments
; ══════════════════════════════════════════════════════════════════════
load_config:
    push rbx
    push r12
    push r13
    push r14
    push r15

    ; Reset alias/bookmark counts (prevent duplicates on reload)
    mov qword [nick_count], 0
    mov qword [nick_storage_pos], 0
    mov qword [gnick_count], 0
    mov qword [gnick_storage_pos], 0
    mov qword [abbrev_count], 0
    mov qword [abbrev_storage_pos], 0
    mov qword [bm_count], 0

    ; Open config file
    mov rax, SYS_OPEN
    lea rdi, [config_path]
    xor esi, esi            ; O_RDONLY
    xor edx, edx
    syscall
    test rax, rax
    js .lc_done             ; no config file, use defaults

    mov rbx, rax            ; fd
    mov rax, SYS_READ
    mov rdi, rbx
    lea rsi, [config_buf]
    mov rdx, 16383
    syscall
    push rax                ; save bytes read
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    pop rax
    test rax, rax
    jle .lc_done

    ; Null-terminate
    mov byte [config_buf + rax], 0

    ; Parse line by line
    lea r12, [config_buf]   ; current position

.lc_next_line:
    cmp byte [r12], 0
    je .lc_done

    ; Skip whitespace
    cmp byte [r12], ' '
    je .lc_skip_ws
    cmp byte [r12], 9       ; tab
    je .lc_skip_ws
    jmp .lc_check_line

.lc_skip_ws:
    inc r12
    jmp .lc_next_line

.lc_check_line:
    ; Skip comments
    cmp byte [r12], '#'
    je .lc_skip_line
    ; Skip empty lines
    cmp byte [r12], 10
    je .lc_skip_newline

    ; Find '=' separator
    mov rsi, r12
.lc_find_eq:
    cmp byte [rsi], 0
    je .lc_skip_line
    cmp byte [rsi], 10
    je .lc_skip_line
    cmp byte [rsi], '='
    je .lc_found_eq
    inc rsi
    jmp .lc_find_eq

.lc_found_eq:
    ; r12 = key start, rsi = '=' position
    ; Trim trailing spaces from key
    mov r13, rsi            ; save '=' pos
    dec rsi
.lc_trim_key:
    cmp rsi, r12
    jle .lc_key_trimmed
    cmp byte [rsi], ' '
    jne .lc_key_trimmed
    dec rsi
    jmp .lc_trim_key
.lc_key_trimmed:
    inc rsi
    mov byte [rsi], 0       ; null-terminate key
    ; r12 = key (null-terminated)

    ; Skip '=' and leading spaces of value
    lea r14, [r13 + 1]
.lc_skip_val_ws:
    cmp byte [r14], ' '
    jne .lc_val_start
    inc r14
    jmp .lc_skip_val_ws
.lc_val_start:
    ; Find end of value (newline or null)
    mov r15, r14
.lc_find_val_end:
    cmp byte [r15], 0
    je .lc_val_end
    cmp byte [r15], 10
    je .lc_val_end
    inc r15
    jmp .lc_find_val_end
.lc_val_end:
    ; Save original end-of-line char and its position for later advance
    movzx ebx, byte [r15]    ; save \n or \0
    ; Trim trailing spaces from value
    mov rsi, r15
    dec rsi
.lc_trim_val:
    cmp rsi, r14
    jl .lc_val_trimmed
    cmp byte [rsi], ' '
    jne .lc_val_trimmed
    dec rsi
    jmp .lc_trim_val
.lc_val_trimmed:
    inc rsi
    push qword 0            ; save whether we stopped at \n or \0
    cmp byte [r15], 10
    jne .lc_no_nl
    mov qword [rsp], 1
.lc_no_nl:
    mov byte [rsi], 0       ; null-terminate value

    ; r12 = key, r14 = value
    ; Route based on key prefix
    ; Check for "nick."
    cmp dword [r12], 'nick'
    jne .lc_not_nick
    cmp byte [r12+4], '.'
    jne .lc_not_nick
    ; Nick: key = nick.NAME, value = expansion
    lea rdi, [r12 + 5]      ; name starts after "nick."
    mov rsi, r14             ; value
    call config_add_nick
    jmp .lc_advance

.lc_not_nick:
    ; Check for "gnick."
    cmp dword [r12], 'gnic'
    jne .lc_not_gnick
    cmp word [r12+4], 'k.'
    jne .lc_not_gnick
    lea rdi, [r12 + 6]
    mov rsi, r14
    call config_add_gnick
    jmp .lc_advance

.lc_not_gnick:
    ; Check for "abbrev."
    cmp dword [r12], 'abbr'
    jne .lc_not_abbrev
    cmp word [r12+4], 'ev'
    jne .lc_not_abbrev
    cmp byte [r12+6], '.'
    jne .lc_not_abbrev
    lea rdi, [r12 + 7]
    mov rsi, r14
    call config_add_abbrev
    jmp .lc_advance

.lc_not_abbrev:
    ; Check for "bm."
    cmp word [r12], 'bm'
    jne .lc_not_bm
    cmp byte [r12+2], '.'
    jne .lc_not_bm
    lea rdi, [r12 + 3]
    mov rsi, r14
    call config_add_bookmark
    jmp .lc_advance

.lc_not_bm:
    ; Check for color settings "c_"
    cmp word [r12], 'c_'
    jne .lc_not_color
    lea rdi, [r12 + 2]
    mov rsi, r14
    call config_set_color
    jmp .lc_advance

.lc_not_color:
    ; Check for "dir_color = pattern code". Value is split into pattern
    ; (everything up to first whitespace) and integer code (rest). Used
    ; by the syntax highlighter to colorise path-shaped tokens.
    mov rdi, r12
    lea rsi, [.str_dir_color]
    call strcmp
    test rax, rax
    jnz .lc_not_dirc
    mov rdi, r14
    call config_add_dir_color
    jmp .lc_advance
.str_dir_color: db "dir_color", 0
.lc_not_dirc:
    ; Check for "completion_limit"
    mov rdi, r12
    lea rsi, [.str_comp_limit]
    call strcmp
    test rax, rax
    jnz .lc_not_complimit
    ; Parse integer value
    mov rdi, r14
    call parse_int
    mov [completion_limit], rax
    jmp .lc_advance
.str_comp_limit: db "completion_limit", 0

.lc_not_complimit:
    ; Check for "slow_command_threshold"
    mov rdi, r12
    lea rsi, [.str_slow_thresh]
    call strcmp
    test rax, rax
    jnz .lc_not_slowthresh
    mov rdi, r14
    call parse_int
    mov [slow_cmd_threshold], rax
    jmp .lc_advance
.str_slow_thresh: db "slow_command_threshold", 0

.lc_not_slowthresh:
    ; Check for boolean config flags
    mov rdi, r12
    lea rsi, [.str_hist_dedup]
    call strcmp
    test rax, rax
    jnz .lc_not_histdedup
    ; Value: "off", "full", "smart"
    cmp byte [r14], 'f'
    jne .lc_hd_not_full
    ; "full"
    and qword [config_flags], ~(1 << CFG_HIST_DEDUP_SMART)
    or qword [config_flags], (1 << CFG_HIST_DEDUP_FULL)
    jmp .lc_advance
.lc_hd_not_full:
    cmp byte [r14], 's'
    jne .lc_hd_off
    ; "smart"
    and qword [config_flags], ~(1 << CFG_HIST_DEDUP_FULL)
    or qword [config_flags], (1 << CFG_HIST_DEDUP_SMART)
    jmp .lc_advance
.lc_hd_off:
    ; "off"
    and qword [config_flags], ~((1 << CFG_HIST_DEDUP_FULL) | (1 << CFG_HIST_DEDUP_SMART))
    jmp .lc_advance
.str_hist_dedup: db "history_dedup", 0

.lc_not_histdedup:
    ; Check boolean flags: show_tips, auto_correct, completion_fuzzy, rprompt, auto_pair
    mov rdi, r12
    lea rsi, [.str_show_tips]
    call strcmp
    test rax, rax
    jnz .lc_not_st
    mov rdi, r14
    mov rsi, CFG_SHOW_TIPS
    call config_set_bool
    jmp .lc_advance
.str_show_tips: db "show_tips", 0

.lc_not_st:
    mov rdi, r12
    lea rsi, [.str_auto_correct]
    call strcmp
    test rax, rax
    jnz .lc_not_ac
    mov rdi, r14
    mov rsi, CFG_AUTO_CORRECT
    call config_set_bool
    jmp .lc_advance
.str_auto_correct: db "auto_correct", 0

.lc_not_ac:
    mov rdi, r12
    lea rsi, [.str_comp_fuzzy]
    call strcmp
    test rax, rax
    jnz .lc_not_cf
    mov rdi, r14
    mov rsi, CFG_COMPLETION_FUZZY
    call config_set_bool
    jmp .lc_advance
.str_comp_fuzzy: db "completion_fuzzy", 0

.lc_not_cf:
    mov rdi, r12
    lea rsi, [.str_rprompt]
    call strcmp
    test rax, rax
    jnz .lc_not_rp
    mov rdi, r14
    mov rsi, CFG_RPROMPT
    call config_set_bool
    jmp .lc_advance
.str_rprompt: db "rprompt", 0

.lc_not_rp:
    mov rdi, r12
    lea rsi, [.str_auto_pair]
    call strcmp
    test rax, rax
    jnz .lc_not_ap
    mov rdi, r14
    mov rsi, CFG_AUTO_PAIR
    call config_set_bool

.lc_advance:
    pop rax                  ; discard old newline flag
    ; r15 = original end position, bl = saved original char (\n or \0)
    lea r12, [r15 + 1]       ; skip past original end char
    cmp bl, 10               ; was it a newline?
    je .lc_next_line
    jmp .lc_done             ; was \0, end of file

.str_auto_pair: db "auto_pair", 0

.lc_not_ap:
    mov rdi, r12
    lea rsi, [.str_show_git_branch]
    call strcmp
    test rax, rax
    jnz .lc_not_sgb
    mov rdi, r14
    mov rsi, CFG_SHOW_GIT_BRANCH
    call config_set_bool
    jmp .lc_advance
.str_show_git_branch: db "show_git_branch", 0

.lc_not_sgb:
    mov rdi, r12
    lea rsi, [.str_git_status_fork]
    call strcmp
    test rax, rax
    jnz .lc_advance
    mov rdi, r14
    mov rsi, CFG_GIT_STATUS_FORK
    call config_set_bool
    jmp .lc_advance
.str_git_status_fork: db "git_status_fork", 0

.lc_skip_newline:
    inc r12
    jmp .lc_next_line

.lc_skip_line:
    ; Skip to next line
.lc_skip_to_nl:
    cmp byte [r12], 0
    je .lc_done
    cmp byte [r12], 10
    je .lc_skip_newline
    inc r12
    jmp .lc_skip_to_nl

.lc_done:
    ; Record config file mtime as our baseline
    sub rsp, 144
    mov rax, SYS_STAT
    lea rdi, [config_path]
    mov rsi, rsp
    syscall
    test rax, rax
    js .lc_no_stat
    mov rax, [rsp + 88]
    mov [config_save_time], rax
.lc_no_stat:
    add rsp, 144
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ── Config helpers ──────────────────────────────────────────────────

; config_add_nick: rdi = name, rsi = value
config_add_nick:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi            ; name
    mov r13, rsi            ; value
    ; Does this name already exist? Redefining a nick REPLACES it.
    ; Appending a second entry left expand_nicks — which takes the first
    ; match — handing back the old value for ever, so `:nick x = new`
    ; looked like it did nothing.
    xor r14d, r14d
.can_find:
    cmp r14, [nick_count]
    jge .can_new
    mov rdi, r12
    mov rsi, [nick_names + r14*8]
    call strcmp
    test rax, rax
    jz .can_store           ; r14 = the entry to overwrite
    inc r14
    jmp .can_find
.can_new:
    cmp r14, MAX_NICKS      ; r14 = nick_count here
    jge .can_done
.can_store:
    ; Get storage position
    lea rbx, [nick_storage]
    add rbx, [nick_storage_pos]
    cmp r14, [nick_count]
    jb .can_value_only      ; replacing: the name is already stored
    ; Copy name
    mov [nick_names + r14*8], rbx
    mov rsi, r12
.can_copy_name:
    mov cl, [rsi]
    mov [rbx], cl
    test cl, cl
    jz .can_name_done
    inc rsi
    inc rbx
    jmp .can_copy_name
.can_name_done:
    inc rbx                 ; past null
.can_value_only:
    ; Copy value. On a replace the old value's bytes stay in the arena:
    ; a nick is redefined a handful of times at most, and reclaiming
    ; them would need a compactor.
    mov [nick_values + r14*8], rbx
    mov rsi, r13
.can_copy_val:
    mov cl, [rsi]
    mov [rbx], cl
    test cl, cl
    jz .can_val_done
    inc rsi
    inc rbx
    jmp .can_copy_val
.can_val_done:
    ; Update storage position
    inc rbx                  ; past null
    mov rax, rbx
    sub rax, nick_storage
    mov [nick_storage_pos], rax
    cmp r14, [nick_count]
    jb .can_done             ; replaced in place → the count is unchanged
    inc qword [nick_count]
.can_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; config_add_gnick: rdi = name, rsi = value
config_add_gnick:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    xor r14d, r14d                ; redefining replaces — see config_add_nick
.cag_find:
    cmp r14, [gnick_count]
    jge .cag_new
    mov rdi, r12
    mov rsi, [gnick_names + r14*8]
    call strcmp
    test rax, rax
    jz .cag_store
    inc r14
    jmp .cag_find
.cag_new:
    cmp r14, MAX_GNICKS
    jge .cag_done
.cag_store:
    lea rbx, [gnick_storage]
    add rbx, [gnick_storage_pos]
    cmp r14, [gnick_count]
    jb .cag_value_only
    mov [gnick_names + r14*8], rbx
    mov rsi, r12
.cag_copy_name:
    mov cl, [rsi]
    mov [rbx], cl
    test cl, cl
    jz .cag_name_done
    inc rsi
    inc rbx
    jmp .cag_copy_name
.cag_name_done:
    inc rbx
.cag_value_only:
    mov [gnick_values + r14*8], rbx
    mov rsi, r13
.cag_copy_val:
    mov cl, [rsi]
    mov [rbx], cl
    test cl, cl
    jz .cag_val_done
    inc rsi
    inc rbx
    jmp .cag_copy_val
.cag_val_done:
    inc rbx
    mov rax, rbx
    sub rax, gnick_storage
    mov [gnick_storage_pos], rax
    cmp r14, [gnick_count]
    jb .cag_done
    inc qword [gnick_count]
.cag_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; config_add_abbrev: rdi = name, rsi = value
config_add_abbrev:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    xor r14d, r14d                ; redefining replaces — see config_add_nick
.cab_find:
    cmp r14, [abbrev_count]
    jge .cab_new
    mov rdi, r12
    mov rsi, [abbrev_names + r14*8]
    call strcmp
    test rax, rax
    jz .cab_store
    inc r14
    jmp .cab_find
.cab_new:
    cmp r14, MAX_ABBREVS
    jge .cab_done
.cab_store:
    lea rbx, [abbrev_storage]
    add rbx, [abbrev_storage_pos]
    cmp r14, [abbrev_count]
    jb .cab_value_only
    mov [abbrev_names + r14*8], rbx
    mov rsi, r12
.cab_copy_name:
    mov cl, [rsi]
    mov [rbx], cl
    test cl, cl
    jz .cab_name_done
    inc rsi
    inc rbx
    jmp .cab_copy_name
.cab_name_done:
    inc rbx
.cab_value_only:
    mov [abbrev_values + r14*8], rbx
    mov rsi, r13
.cab_copy_val:
    mov cl, [rsi]
    mov [rbx], cl
    test cl, cl
    jz .cab_val_done
    inc rsi
    inc rbx
    jmp .cab_copy_val
.cab_val_done:
    inc rbx
    mov rax, rbx
    sub rax, abbrev_storage
    mov [abbrev_storage_pos], rax
    cmp r14, [abbrev_count]
    jb .cab_done
    inc qword [abbrev_count]
.cab_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; config_add_bookmark: rdi = name, rsi = value (path [#tag1 #tag2])
config_add_bookmark:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi            ; name
    mov r13, rsi            ; value (path + optional tags)
    ; Does this name already exist? Re-bookmarking a name REPLACES it,
    ; the same as :nick. A second entry would shadow the first for ever
    ; (lookups take the first match) and both would go into ~/.barerc.
    xor r14d, r14d
.cabm_find:
    cmp r14, [bm_count]
    jge .cabm_new
    mov rdi, r12
    mov rsi, [bm_names + r14*8]
    call strcmp
    test rax, rax
    jz .cabm_store          ; r14 = the entry to overwrite
    inc r14
    jmp .cabm_find
.cabm_new:
    cmp r14, MAX_BOOKMARKS  ; r14 = bm_count here
    jge .cabm_done
.cabm_store:
    lea rbx, [bm_storage]
    add rbx, [bm_storage_pos]
    cmp r14, [bm_count]
    jb .cabm_value_only     ; replacing: the name is already stored
    ; Copy name
    mov [bm_names + r14*8], rbx
    mov rsi, r12
.cabm_cn:
    mov cl, [rsi]
    mov [rbx], cl
    test cl, cl
    jz .cabm_cn_done
    inc rsi
    inc rbx
    jmp .cabm_cn
.cabm_cn_done:
    inc rbx

.cabm_value_only:
    ; Parse value: path is before first #, tags after
    mov [bm_paths + r14*8], rbx
    mov rsi, r13
    mov qword [bm_tags + r14*8], 0
.cabm_cp:
    mov cl, [rsi]
    test cl, cl
    jz .cabm_path_done
    cmp cl, '#'
    je .cabm_tags_start
    mov [rbx], cl
    inc rsi
    inc rbx
    jmp .cabm_cp
.cabm_tags_start:
    ; Trim trailing space from path
    dec rbx
    cmp byte [rbx], ' '
    jne .cabm_no_trim_path
    mov byte [rbx], 0
    inc rbx
    jmp .cabm_save_tags
.cabm_no_trim_path:
    inc rbx
    mov byte [rbx], 0
    inc rbx
.cabm_save_tags:
    ; Copy tags
    mov [bm_tags + r14*8], rbx
.cabm_ct:
    mov cl, [rsi]
    mov [rbx], cl
    test cl, cl
    jz .cabm_tags_done
    inc rsi
    inc rbx
    jmp .cabm_ct
.cabm_tags_done:
    inc rbx
    jmp .cabm_inc
.cabm_path_done:
    mov byte [rbx], 0
    inc rbx
.cabm_inc:
    mov rax, rbx
    sub rax, bm_storage
    mov [bm_storage_pos], rax
    cmp r14, [bm_count]
    jb .cabm_done            ; replaced in place → the count is unchanged
    inc qword [bm_count]
.cabm_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; config_set_color: rdi = color name (after "c_"), rsi = value string
; config_set_color: rdi = color name (after "c_"), rsi = value string
; Table-driven: searches color_name_table for match
config_set_color:
    mov qword [config_dirty], 1
    push rbx
    push r12
    push r13
    mov r12, rsi            ; value string
    mov r13, rdi            ; color name

    ; Search color_name_table for matching name
    xor ebx, ebx
.cs_search:
    cmp rbx, NUM_COLORS
    jge .cs_done
    push rbx
    mov rdi, r13
    mov rsi, [color_name_table + rbx*8]
    call strcmp
    pop rbx
    test rax, rax
    jz .cs_found
    inc rbx
    jmp .cs_search

.cs_found:
    ; rbx = color index, r12 = value string
    mov rdi, r12
    call parse_int
    mov byte [color_settings + rbx], al
.cs_done:
    pop r13
    pop r12
    pop rbx
    ret

; config_set_bool: rdi = value string ("true"/"false"), rsi = bit index
config_set_bool:
    cmp byte [rdi], 't'
    je .csb_true
    cmp byte [rdi], '1'
    je .csb_true
    ; false: clear bit
    mov rcx, rsi
    mov rax, 1
    shl rax, cl
    not rax
    and [config_flags], rax
    ret
.csb_true:
    mov rcx, rsi
    mov rax, 1
    shl rax, cl
    or [config_flags], rax
    ret

; emit_path_token — render a token through dir_color pattern matching.
; Walks the token byte-by-byte; at each position, scans every configured
; pattern for a substring match starting at that position whose entire
; length still fits inside the token. First hit wins (table is in
; user-defined order; put more-specific entries first). A match emits
; `\033[38;5;Nm` + matched bytes + restore-sequence; non-match emits
; one byte verbatim.
;
; In:  rdi = token bytes ptr,    rsi = token length,
;      rdx = output cursor,       rcx = restore-sequence ptr,
;      r8  = restore-sequence length (0 → emit "\033[0m" instead).
; Out: rax = bytes written into output (cursor delta).
;
; The restore sequence lets the caller resume the OUTER color after a
; match — e.g. the prompt's CWD render passes "\033[38;5;81m" so the
; non-matched parts of the path stay in c_cwd color rather than going
; to terminal default.
;
; Register convention inside this routine:
;   r12 = token base, r13 = token length, r14 = output base,
;   r15 = output cursor, rbx = read index in token,
;   rbp = matched pattern index (when in .ept_match).
emit_path_token:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rdx
    mov [emit_path_restore_ptr], rcx
    mov [emit_path_restore_len], r8
    xor ebx, ebx
.ept_loop:
    cmp rbx, r13
    jge .ept_done
    ; Try each configured pattern at position rbx.
    xor ecx, ecx
.ept_try:
    cmp rcx, [dir_color_count]
    jge .ept_no_match
    mov rdi, [dir_color_pat_lens + rcx*8]
    mov r8, r13
    sub r8, rbx
    cmp rdi, r8
    jg .ept_next_pat
    mov rsi, [dir_color_pat_ptrs + rcx*8]
    lea r9, [r12 + rbx]
    xor edx, edx
.ept_cmp:
    cmp rdx, rdi
    jge .ept_match
    mov al, [rsi + rdx]
    cmp al, [r9 + rdx]
    jne .ept_next_pat
    inc rdx
    jmp .ept_cmp
.ept_next_pat:
    inc rcx
    jmp .ept_try

.ept_no_match:
    ; No pattern matched at rbx — copy one byte and advance.
    mov al, [r12 + rbx]
    mov [r15], al
    inc r15
    inc rbx
    jmp .ept_loop

.ept_match:
    mov rbp, rcx                          ; rbp = matched pattern index
    movzx eax, byte [dir_color_codes + rbp]
    ; "\033[38;5;"
    mov rdi, r15
    mov byte [rdi+0], 27
    mov byte [rdi+1], '['
    mov byte [rdi+2], '3'
    mov byte [rdi+3], '8'
    mov byte [rdi+4], ';'
    mov byte [rdi+5], '5'
    mov byte [rdi+6], ';'
    add rdi, 7
    ; itoa rax (0..255) → rdi advances past digits
    cmp rax, 100
    jl .ept_code_lt100
    mov rcx, 100
    xor edx, edx
    div rcx
    add al, '0'
    mov [rdi], al
    inc rdi
    mov rax, rdx
    mov rcx, 10
    xor edx, edx
    div rcx
    add al, '0'
    mov [rdi], al
    inc rdi
    add dl, '0'
    mov [rdi], dl
    inc rdi
    jmp .ept_code_done
.ept_code_lt100:
    cmp rax, 10
    jl .ept_code_lt10
    mov rcx, 10
    xor edx, edx
    div rcx
    add al, '0'
    mov [rdi], al
    inc rdi
    add dl, '0'
    mov [rdi], dl
    inc rdi
    jmp .ept_code_done
.ept_code_lt10:
    add al, '0'
    mov [rdi], al
    inc rdi
.ept_code_done:
    mov byte [rdi], 'm'
    inc rdi
    mov r15, rdi
    ; Copy matched substring (length = pat_lens[rbp]).
    mov rcx, [dir_color_pat_lens + rbp*8]
    lea rsi, [r12 + rbx]
    add rbx, rcx                          ; advance read past match
.ept_copy:
    test rcx, rcx
    jz .ept_copy_done
    mov al, [rsi]
    mov [r15], al
    inc rsi
    inc r15
    dec rcx
    jmp .ept_copy
.ept_copy_done:
    ; Restore outer state. If the caller didn't supply one, use
    ; "\033[0m" (revert to terminal default).
    mov rcx, [emit_path_restore_len]
    test rcx, rcx
    jz .ept_default_reset
    mov rsi, [emit_path_restore_ptr]
.ept_restore_copy:
    test rcx, rcx
    jz .ept_loop
    mov al, [rsi]
    mov [r15], al
    inc rsi
    inc r15
    dec rcx
    jmp .ept_restore_copy
.ept_default_reset:
    mov byte [r15+0], 27
    mov byte [r15+1], '['
    mov byte [r15+2], '0'
    mov byte [r15+3], 'm'
    add r15, 4
    jmp .ept_loop

.ept_done:
    mov rax, r15
    sub rax, r14
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; find_dir_color_for_path — does any dir_color pattern occur as a
; substring of the path? First match wins.
;
; In:  rdi = path bytes ptr, rsi = path length
; Out: rax = 256-color code (1..255) of the first matching pattern,
;      or 0 if no pattern matches (or table is empty).
find_dir_color_for_path:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov rax, [dir_color_count]
    test rax, rax
    jz .fdc_none
    xor ebx, ebx
.fdc_pat_loop:
    cmp rbx, [dir_color_count]
    jge .fdc_none
    mov r14, [dir_color_pat_ptrs + rbx*8]
    mov r15, [dir_color_pat_lens + rbx*8]
    test r15, r15
    jz .fdc_pat_next
    cmp r15, r13
    jg .fdc_pat_next
    mov rcx, r13
    sub rcx, r15
    inc rcx
    xor edx, edx
.fdc_slide:
    cmp rdx, rcx
    jge .fdc_pat_next
    xor r8d, r8d
.fdc_cmp:
    cmp r8, r15
    jge .fdc_hit
    mov al, [r14 + r8]
    mov r9, r12
    add r9, rdx
    cmp al, [r9 + r8]
    jne .fdc_slide_next
    inc r8
    jmp .fdc_cmp
.fdc_slide_next:
    inc rdx
    jmp .fdc_slide
.fdc_hit:
    movzx eax, byte [dir_color_codes + rbx]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.fdc_pat_next:
    inc rbx
    jmp .fdc_pat_loop
.fdc_none:
    xor eax, eax
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Splits at first whitespace. Pattern → dir_color_pool, code → 256-color
; index parsed as decimal. Silently drops the line if the table is full,
; if the pool is full, or if the value can't be split.
config_add_dir_color:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rax, [dir_color_count]
    cmp rax, DIR_COLOR_MAX
    jge .cadc_done
    ; r12 = pattern start
    mov r12, rdi
    ; Find first whitespace = pattern end
    mov r13, rdi
.cadc_find_ws:
    movzx eax, byte [r13]
    test al, al
    jz .cadc_done                     ; no code → bad line
    cmp al, ' '
    je .cadc_have_end
    cmp al, 9
    je .cadc_have_end
    inc r13
    jmp .cadc_find_ws
.cadc_have_end:
    ; r13 = pattern end (whitespace position)
    mov r14, r13
    sub r14, r12                       ; r14 = pattern length
    jz .cadc_done                      ; empty pattern
    ; Skip whitespace to code
.cadc_skip_ws:
    movzx eax, byte [r13]
    test al, al
    jz .cadc_done
    cmp al, ' '
    je .cadc_skip_one
    cmp al, 9
    je .cadc_skip_one
    jmp .cadc_have_code
.cadc_skip_one:
    inc r13
    jmp .cadc_skip_ws
.cadc_have_code:
    ; r13 = first non-whitespace after pattern → start of integer code
    mov rdi, r13
    call parse_int                     ; rax = code (256-color index)
    test rax, rax
    jz .cadc_done                      ; 0 = unset, treat as malformed
    cmp rax, 255
    ja .cadc_done
    mov r15, rax                       ; r15 = code byte
    ; Reserve space in dir_color_pool: pattern_length + 1 (NUL).
    mov rbx, [dir_color_pool_pos]
    mov rax, rbx
    add rax, r14
    inc rax
    cmp rax, DIR_COLOR_POOL_SZ
    jg .cadc_done                      ; pool full
    lea rdi, [dir_color_pool + rbx]
    mov rcx, [dir_color_count]
    mov [dir_color_pat_ptrs + rcx*8], rdi
    mov [dir_color_pat_lens + rcx*8], r14
    mov al, r15b
    mov [dir_color_codes + rcx], al
    inc qword [dir_color_count]
    ; Copy pattern bytes
    mov rsi, r12
    mov rcx, r14
.cadc_copy:
    test rcx, rcx
    jz .cadc_copied
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jmp .cadc_copy
.cadc_copied:
    mov byte [rdi], 0
    inc rdi
    sub rdi, dir_color_pool
    mov [dir_color_pool_pos], rdi
.cadc_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; parse_int: rdi = string, returns rax = integer
parse_int:
    xor eax, eax
    xor ecx, ecx
.pi_loop:
    movzx ecx, byte [rdi]
    test cl, cl
    jz .pi_done
    sub cl, '0'
    js .pi_done
    cmp cl, 9
    ja .pi_done
    imul rax, 10
    add rax, rcx
    inc rdi
    jmp .pi_loop
.pi_done:
    ret

; ══════════════════════════════════════════════════════════════════════
; Dynamic prompt: user@host: ~/cwd (git-branch) >
; ══════════════════════════════════════════════════════════════════════
print_prompt_dynamic:
    push rbx
    push r12

    ; Get terminal width
    sub rsp, 8
    mov rax, SYS_IOCTL
    mov rdi, 1              ; stdout
    mov rsi, TIOCGWINSZ
    lea rdx, [rsp]
    syscall
    movzx eax, word [rsp + 2]  ; ws_col
    test eax, eax
    jnz .ppd_got_width
    mov eax, 80
.ppd_got_width:
    mov [term_width], rax
    add rsp, 8

    ; Set window title: bare: /cwd
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.ppd_osc]
    mov rdx, 4
    syscall
    ; Write cwd
    lea rdi, [cwd_buf]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [cwd_buf]
    syscall
    ; Write BEL to end OSC
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.ppd_bel]
    mov rdx, 1
    syscall

    ; Emit OSC 7 (cwd) so terminal can track working directory
    ; Format: ESC]7;file://hostname/path ESC backslash
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.ppd_osc7]
    mov rdx, .ppd_osc7_len
    syscall
    lea rdi, [hostname_buf]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [hostname_buf]
    syscall
    lea rdi, [cwd_buf]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [cwd_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.ppd_st]
    mov rdx, 2
    syscall

    ; Print username with color (use root colors if UID=0)
    mov rax, SYS_GETUID
    syscall
    test eax, eax
    jnz .ppd_not_root
    movzx eax, byte [color_settings + C_USER_ROOT]
    jmp .ppd_user_color
.ppd_not_root:
    movzx eax, byte [color_settings + C_USER]
.ppd_user_color:
    lea rdi, [tmp_buf]
    call write_fg_color
    mov r12, rax            ; length of color escape
    ; Write color + username
    lea rdi, [username_buf]
    call strlen
    mov rcx, rax
    ; Copy username after color escape
    lea rsi, [username_buf]
    lea rdi, [tmp_buf + r12]
    mov rdx, rcx
.ppd_copy_user:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rdx
    jnz .ppd_copy_user
    add r12, rcx

    ; @
    mov byte [tmp_buf + r12], '@'
    inc r12

    ; hostname with color (root check cached from username)
    mov rax, SYS_GETUID
    syscall
    test eax, eax
    jnz .ppd_host_not_root
    movzx eax, byte [color_settings + C_HOST_ROOT]
    jmp .ppd_host_color
.ppd_host_not_root:
    movzx eax, byte [color_settings + C_HOST]
.ppd_host_color:
    lea rdi, [tmp_buf + r12]
    call write_fg_color
    add r12, rax
    lea rsi, [hostname_buf]
    lea rdi, [tmp_buf + r12]
.ppd_copy_host:
    mov al, [rsi]
    test al, al
    jz .ppd_host_done
    mov [rdi], al
    inc rsi
    inc rdi
    inc r12
    jmp .ppd_copy_host
.ppd_host_done:

    ; Reset + ": "
    lea rdi, [tmp_buf + r12]
    mov dword [rdi], 0x5b1b     ; ESC [
    mov byte [rdi+2], '0'
    mov byte [rdi+3], 'm'
    add r12, 4
    mov word [tmp_buf + r12], ': '
    add r12, 2

    ; CWD with tilde substitution and color. Phase 1: build the
    ; displayed path into path_buf (~ substitution + optional trailing
    ; '/'). Phase 2: scan dir_color patterns against the built path —
    ; first hit wins, and its 256-color code applies to the WHOLE path
    ; (matches rush's UX: a single matched substring colors the entire
    ; rendered path, not just the matched range). No match → c_cwd.
    push r13
    xor r13d, r13d                    ; r13 = path_buf write index
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .ppd_path_no_tilde
    mov rsi, rax
    lea rdi, [cwd_buf]
.ppd_path_cmp_home:
    mov cl, [rsi]
    test cl, cl
    jz .ppd_path_home_match
    cmp cl, [rdi]
    jne .ppd_path_no_tilde
    inc rsi
    inc rdi
    jmp .ppd_path_cmp_home
.ppd_path_home_match:
    mov byte [path_buf + r13], '~'
    inc r13
.ppd_path_copy_rest:
    mov al, [rdi]
    test al, al
    jz .ppd_path_built
    mov [path_buf + r13], al
    inc rdi
    inc r13
    jmp .ppd_path_copy_rest
.ppd_path_no_tilde:
    lea rsi, [cwd_buf]
.ppd_path_copy_full:
    mov al, [rsi]
    test al, al
    jz .ppd_path_built
    mov [path_buf + r13], al
    inc rsi
    inc r13
    jmp .ppd_path_copy_full
.ppd_path_built:
    cmp r13, 1
    jle .ppd_path_no_slash
    cmp byte [path_buf + r13 - 1], '/'
    je .ppd_path_no_slash
    mov byte [path_buf + r13], '/'
    inc r13
.ppd_path_no_slash:
    ; Decide foreground color: pattern match → its code, else c_cwd.
    lea rdi, [path_buf]
    mov rsi, r13
    call find_dir_color_for_path        ; rax = code or 0
    test rax, rax
    jnz .ppd_path_have_dc_color
    movzx eax, byte [color_settings + C_CWD]
.ppd_path_have_dc_color:
    lea rdi, [tmp_buf + r12]
    call write_fg_color
    add r12, rax
    ; Emit the path bytes verbatim — color was just set above.
    lea rsi, [path_buf]
    xor ecx, ecx
.ppd_path_emit_loop:
    cmp rcx, r13
    jge .ppd_path_emitted
    mov al, [rsi + rcx]
    mov [tmp_buf + r12], al
    inc r12
    inc rcx
    jmp .ppd_path_emit_loop
.ppd_path_emitted:
    pop r13

    ; Try to detect git branch
    call detect_git_branch
    test rax, rax
    jz .ppd_no_git

    ; Git indicator: " (branch)" or just dirty marker
    ; Reset color first
    lea rdi, [tmp_buf + r12]
    mov dword [rdi], 0x5b1b
    mov byte [rdi+2], '0'
    mov byte [rdi+3], 'm'
    add r12, 4
    mov byte [tmp_buf + r12], ' '
    inc r12

    ; Check if branch name should be shown
    test qword [config_flags], (1 << CFG_SHOW_GIT_BRANCH)
    jz .ppd_git_dirty_only

    ; Show "(branch)" with color
    mov byte [tmp_buf + r12], '('
    inc r12
    movzx eax, byte [color_settings + C_GIT]
    lea rdi, [tmp_buf + r12]
    call write_fg_color
    add r12, rax
    lea rsi, [git_branch_buf]
.ppd_copy_git:
    mov al, [rsi]
    test al, al
    jz .ppd_git_branch_done
    cmp al, 10
    je .ppd_git_branch_done
    mov [tmp_buf + r12], al
    inc rsi
    inc r12
    jmp .ppd_copy_git
.ppd_git_branch_done:
    lea rdi, [tmp_buf + r12]
    mov dword [rdi], 0x5b1b
    mov byte [rdi+2], '0'
    mov byte [rdi+3], 'm'
    add r12, 4
    mov byte [tmp_buf + r12], ')'
    inc r12

.ppd_git_dirty_only:
    ; Check git dirty status: stat .git/index and compare with HEAD ref
    ; If .git/index mtime > .git/refs/heads/<branch> mtime, show red dot
    ; Otherwise show green dot
    call check_git_dirty
    test rax, rax
    jz .ppd_git_clean
    ; Dirty: red middle dot
    mov byte [tmp_buf + r12], 27
    mov byte [tmp_buf + r12 + 1], '['
    mov byte [tmp_buf + r12 + 2], '3'
    mov byte [tmp_buf + r12 + 3], '1'
    mov byte [tmp_buf + r12 + 4], 'm'
    add r12, 5
    mov byte [tmp_buf + r12], 0xC2
    mov byte [tmp_buf + r12 + 1], 0xB7
    add r12, 2
    jmp .ppd_git_reset
.ppd_git_clean:
    ; Clean: green middle dot
    mov byte [tmp_buf + r12], 27
    mov byte [tmp_buf + r12 + 1], '['
    mov byte [tmp_buf + r12 + 2], '3'
    mov byte [tmp_buf + r12 + 3], '2'
    mov byte [tmp_buf + r12 + 4], 'm'
    add r12, 5
    mov byte [tmp_buf + r12], 0xC2
    mov byte [tmp_buf + r12 + 1], 0xB7
    add r12, 2
.ppd_git_reset:
    lea rdi, [tmp_buf + r12]
    mov dword [rdi], 0x5b1b
    mov byte [rdi+2], '0'
    mov byte [rdi+3], 'm'
    add r12, 4

.ppd_no_git:
    ; Reset + " > "
    lea rdi, [tmp_buf + r12]
    mov dword [rdi], 0x5b1b
    mov byte [rdi+2], '0'
    mov byte [rdi+3], 'm'
    add r12, 4
    mov byte [tmp_buf + r12], ' '
    inc r12
    ; Prompt char with color
    movzx eax, byte [color_settings + C_PROMPT]
    lea rdi, [tmp_buf + r12]
    call write_fg_color
    add r12, rax
    mov byte [tmp_buf + r12], '>'
    inc r12
    ; Reset
    lea rdi, [tmp_buf + r12]
    mov dword [rdi], 0x5b1b
    mov byte [rdi+2], '0'
    mov byte [rdi+3], 'm'
    add r12, 4
    mov byte [tmp_buf + r12], ' '
    inc r12

    ; Calculate visible prompt width (scan tmp_buf, skip ANSI escapes)
    xor ebx, ebx            ; visible char count
    xor ecx, ecx            ; position in buffer
.ppd_vis_count:
    cmp rcx, r12
    jge .ppd_vis_done
    movzx eax, byte [tmp_buf + rcx]
    cmp al, 27                ; ESC
    je .ppd_skip_esc
    ; Skip UTF-8 continuation bytes (10xxxxxx = 0x80-0xBF)
    cmp al, 0x80
    jb .ppd_vis_ascii
    cmp al, 0xBF
    jbe .ppd_vis_cont         ; continuation byte, don't count
.ppd_vis_ascii:
    inc rbx                   ; count as 1 visible character
.ppd_vis_cont:
    inc rcx
    jmp .ppd_vis_count
.ppd_skip_esc:
    inc rcx                  ; skip ESC
.ppd_skip_esc_inner:
    cmp rcx, r12
    jge .ppd_vis_done
    movzx eax, byte [tmp_buf + rcx]
    inc rcx
    ; ESC sequences end at a letter (A-Z, a-z) but not [
    cmp al, '['
    je .ppd_skip_esc_inner
    cmp al, ';'
    je .ppd_skip_esc_inner
    cmp al, '0'
    jl .ppd_esc_end
    cmp al, '9'
    jle .ppd_skip_esc_inner
.ppd_esc_end:
    jmp .ppd_vis_count
.ppd_vis_done:
    mov [prompt_visible_width], rbx

    ; Write or buffer the prompt
    cmp qword [render_to_buf], 0
    jne .ppd_to_buf
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [tmp_buf]
    mov rdx, r12
    syscall
    jmp .ppd_write_done
.ppd_to_buf:
    ; Copy prompt from tmp_buf into render_buf
    lea rsi, [tmp_buf]
    mov rcx, r12
    mov rdi, [render_pos]
    lea rdi, [render_buf + rdi]
    xor eax, eax
.ppd_buf_copy:
    cmp rax, rcx
    jge .ppd_buf_done
    movzx edx, byte [rsi + rax]
    mov [rdi + rax], dl
    inc rax
    jmp .ppd_buf_copy
.ppd_buf_done:
    add [render_pos], rcx
.ppd_write_done:

    pop r12
    pop rbx
    ret

.ppd_osc: db 27, "]2;"         ; OSC set title
.ppd_bel: db 7                  ; BEL (end OSC)
.ppd_osc7: db 27, "]7;file://" ; OSC 7 cwd notification
.ppd_osc7_len equ $ - .ppd_osc7
.ppd_st: db 27, "\"            ; ST (string terminator)

; write_fg_color: al = 256-color code, rdi = buffer
; Returns: rax = bytes written
; Writes ESC[38;5;XXXm
; write_fg_color: eax = 256-color code, rdi = buffer
; Returns: rax = bytes written
; Writes ESC[38;5;XXXm
write_fg_color:
    push rbx
    push r12
    mov rbx, rdi
    movzx r12d, al          ; save color code
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    mov byte [rdi+2], '3'
    mov byte [rdi+3], '8'
    mov byte [rdi+4], ';'
    mov byte [rdi+5], '5'
    mov byte [rdi+6], ';'
    lea rdi, [rbx + 7]
    mov rax, r12
    call itoa
    add rax, 7
    mov byte [rbx + rax], 'm'
    inc rax
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Detect git branch by reading .git/HEAD
; Returns: rax = 1 if found (branch in git_branch_buf), 0 if not
; ══════════════════════════════════════════════════════════════════════
detect_git_branch:
    push rbx
    push r12
    push r13

    ; Try current dir and up to 10 parents
    lea r12, [cwd_buf]
    mov r13, 10

.dgb_try:
    ; Build path: cwd + /.git/HEAD
    lea rdi, [git_head_buf]
    mov rsi, r12
    call strcpy_rsi_rdi
.dgb_append_git:
    lea rsi, [git_head_file]
    call strcpy_rsi_rdi

.dgb_try_open:
    mov rax, SYS_OPEN
    lea rdi, [git_head_buf]
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    jns .dgb_found_file

    ; Go up one directory
    dec r13
    jz .dgb_not_found

    ; Find last / in path and truncate
    lea rdi, [git_head_buf]
    ; Actually, we need to modify the path we're checking
    ; Find last / in current search path
    mov rsi, r12
    call strlen
    add rsi, rax
    dec rsi
.dgb_find_slash:
    cmp rsi, r12
    jle .dgb_not_found
    cmp byte [rsi], '/'
    je .dgb_truncate
    dec rsi
    jmp .dgb_find_slash
.dgb_truncate:
    ; Copy truncated path to git_head_buf temporarily
    mov rcx, rsi
    sub rcx, r12
    jz .dgb_not_found
    lea rdi, [git_head_buf]
    mov rsi, r12
    rep movsb
    mov byte [rdi], 0
    lea r12, [git_head_buf]
    jmp .dgb_try

.dgb_found_file:
    ; Save git root path (r12 points to the dir containing .git)
    push rax
    ; Save git root: git_head_buf has "<root>/.git/HEAD"
    ; Copy to git_root_buf, then strip "/.git/HEAD" (10 chars)
    lea rdi, [git_root_buf]
    lea rsi, [git_head_buf]
    call strcpy_rsi_rdi
    ; Strip /.git/HEAD from end (10 chars)
    sub rax, 10
    js .dgb_root_ok
    mov byte [git_root_buf + rax], 0
.dgb_root_ok:
    pop rax
    mov rbx, rax            ; fd
    mov rax, SYS_READ
    mov rdi, rbx
    lea rsi, [git_branch_buf]
    mov rdx, 126
    syscall
    push rax
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    pop rax
    test rax, rax
    jle .dgb_not_found

    mov byte [git_branch_buf + rax], 0

    ; Check if it starts with "ref: refs/heads/"
    lea rsi, [git_branch_buf]
    lea rdi, [git_head_prefix]
.dgb_cmp_prefix:
    mov cl, [rdi]
    test cl, cl
    jz .dgb_prefix_match
    cmp cl, [rsi]
    jne .dgb_detached
    inc rsi
    inc rdi
    jmp .dgb_cmp_prefix

.dgb_prefix_match:
    ; rsi points to branch name, copy to start of git_branch_buf
    lea rdi, [git_branch_buf]
.dgb_copy_branch:
    mov al, [rsi]
    test al, al
    jz .dgb_branch_done
    cmp al, 10
    je .dgb_branch_done
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .dgb_copy_branch
.dgb_branch_done:
    mov byte [rdi], 0
    mov rax, 1
    pop r13
    pop r12
    pop rbx
    ret

.dgb_detached:
    ; Detached HEAD, show first 8 chars of hash
    lea rsi, [git_branch_buf]
    mov byte [rsi + 8], 0
    mov rax, 1
    pop r13
    pop r12
    pop rbx
    ret

.dgb_not_found:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Nick expansion: check if argv[0] matches a nick, expand if so
; rdi = pointer to argv array (e.g., expanded_argv or argv_ptrs)
; Modifies the line_buf with expanded command before re-parsing
; Returns: rax = 1 if expanded, 0 if not
; ══════════════════════════════════════════════════════════════════════
expand_nicks:
    push rbx
    push r12
    push r13

    mov r12, rdi            ; argv array
    mov rdi, [r12]          ; argv[0]
    test rdi, rdi
    jz .en_no

    ; Search nick_names
    xor ecx, ecx
.en_search:
    cmp rcx, [nick_count]
    jge .en_no
    push rcx
    mov rsi, [nick_names + rcx*8]
    call strcmp
    pop rcx
    test rax, rax
    jz .en_found
    mov rdi, [r12]          ; restore rdi for next compare
    inc rcx
    jmp .en_search

.en_found:
    ; No guard needed: the caller (parse_and_exec_simple) already
    ; skips nick expansion on the re-parsed result, preventing recursion.
    ; Build expanded line: nick_value + rest of original args
    lea rdi, [nick_expand_buf]
    mov rsi, [nick_values + rcx*8]
    ; Copy nick expansion
    call strcpy_rsi_rdi
    ; Append remaining args from argv[1..]
    mov rcx, 1
.en_append_args:
    mov rsi, [r12 + rcx*8]
    test rsi, rsi
    jz .en_apply
    mov byte [rdi], ' '
    inc rdi
.en_copy_arg:
    mov al, [rsi]
    test al, al
    jz .en_arg_done
    ; Re-escape spaces with backslash
    cmp al, ' '
    jne .en_no_esc
    mov byte [rdi], '\'
    inc rdi
.en_no_esc:
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .en_copy_arg
.en_arg_done:
    inc rcx
    jmp .en_append_args

.en_apply:
    mov byte [rdi], 0
    ; The expansion stays in nick_expand_buf. Copying it over line_buf
    ; (as before v0.2.48) moved the chain runner's pointers into the
    ; middle of the new text: `w; echo b` ran `o`.
    mov rax, 1
    pop r13
    pop r12
    pop rbx
    ret

.en_no:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; rdi = text. eax = 1 when it holds ; | or & outside quotes, so it is a
; line to run through the chain parser, not a word list.
nick_has_operator:
    xor eax, eax
    xor ecx, ecx            ; 0 = unquoted, else the open quote byte
.nho_loop:
    movzx edx, byte [rdi]
    test dl, dl
    jz .nho_ret
    inc rdi
    test ecx, ecx
    jnz .nho_quoted
    cmp dl, '"'
    je .nho_open
    cmp dl, 0x27
    je .nho_open
    cmp dl, ';'
    je .nho_yes
    cmp dl, '|'
    je .nho_yes
    cmp dl, '&'
    je .nho_yes
    jmp .nho_loop
.nho_open:
    mov ecx, edx
    jmp .nho_loop
.nho_quoted:
    cmp dl, cl
    jne .nho_loop
    xor ecx, ecx
    jmp .nho_loop
.nho_yes:
    mov eax, 1
.nho_ret:
    ret

; Run nick_expand_buf as if typed. The chain arrays are shared, so the
; caller's chain is saved around the call, and the text moves to the
; stack so an inner nick may reuse nick_expand_buf. nick_depth stops a
; nick whose value names itself.
%define NICK_MAX_DEPTH 8
%define NRL_TEXT  4096
%define NRL_FRAME ((NRL_TEXT + MAX_CHAIN * 9 + 8 + 15) & ~15) ; text + chain state
nick_run_line:
    cmp byte [nick_depth], NICK_MAX_DEPTH
    jae .nrl_done
    inc byte [nick_depth]
    sub rsp, NRL_FRAME
    lea rsi, [chain_cmds]
    lea rdi, [rsp + NRL_TEXT]
    mov ecx, chain_count + 8 - chain_cmds
    rep movsb
    lea rsi, [nick_expand_buf]
    mov rdi, rsp
    call strcpy_rsi_rdi
    mov rdi, rsp
    call execute_chained_line
    lea rsi, [rsp + NRL_TEXT]
    lea rdi, [chain_cmds]
    mov ecx, chain_count + 8 - chain_cmds
    rep movsb
    add rsp, NRL_FRAME
    dec byte [nick_depth]
.nrl_done:
    ret

; ══════════════════════════════════════════════════════════════════════
; Colon command handlers
; ══════════════════════════════════════════════════════════════════════

; :nick [name = value | -name]
handle_nick:
    push rbx
    push r12
    mov r12, rdi            ; argv array

    ; No args: list all nicks
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hn_list
    mov qword [config_dirty], 1

    ; Check for -name (delete)
    cmp byte [rdi], '-'
    je .hn_delete

    ; Otherwise: name = value
    ; Find '=' in remaining args
    ; Reconstruct: argv[1] = name, argv[2] = "=", argv[3..] = value
    mov rdi, [r12 + 8]      ; name
    mov rsi, [r12 + 16]     ; should be "="
    test rsi, rsi
    jz .hn_error
    cmp byte [rsi], '='
    jne .hn_error
    mov rsi, [r12 + 24]     ; value start
    test rsi, rsi
    jz .hn_error

    ; Build the full value from argv[3..]
    push rdi                ; save name
    lea rbx, [nick_expand_buf]
    mov rcx, 3
.hn_build_val:
    mov rsi, [r12 + rcx*8]
    test rsi, rsi
    jz .hn_val_built
    cmp rcx, 3
    je .hn_no_space
    mov byte [rbx], ' '
    inc rbx
.hn_no_space:
    ; Copy arg
.hn_copy_varg:
    mov al, [rsi]
    test al, al
    jz .hn_varg_done
    mov [rbx], al
    inc rsi
    inc rbx
    jmp .hn_copy_varg
.hn_varg_done:
    inc rcx
    jmp .hn_build_val
.hn_val_built:
    mov byte [rbx], 0
    pop rdi                 ; name
    lea rsi, [nick_expand_buf]
    call config_add_nick
    jmp .hn_done

.hn_delete:
    ; Delete nick by name (skip the '-')
    lea rdi, [rdi + 1]
    xor ecx, ecx
.hn_del_search:
    cmp rcx, [nick_count]
    jge .hn_done
    push rcx
    mov rsi, [nick_names + rcx*8]
    call strcmp
    pop rcx
    test rax, rax
    jz .hn_del_found
    mov rdi, [r12 + 8]
    inc rdi                 ; skip '-'
    inc rcx
    jmp .hn_del_search
.hn_del_found:
    ; Shift remaining entries down
    mov rdx, [nick_count]
    dec rdx
    mov [nick_count], rdx
.hn_del_shift:
    cmp rcx, rdx
    jge .hn_done
    mov rax, [nick_names + rcx*8 + 8]
    mov [nick_names + rcx*8], rax
    mov rax, [nick_values + rcx*8 + 8]
    mov [nick_values + rcx*8], rax
    inc rcx
    jmp .hn_del_shift

.hn_list:
    xor ecx, ecx
.hn_list_loop:
    cmp rcx, [nick_count]
    jge .hn_done
    push rcx
    ; Print name
    mov rsi, [nick_names + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [nick_names + rcx*8]
    syscall
    ; Print " = "
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    ; Print value
    mov rcx, [rsp]
    mov rsi, [nick_values + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [nick_values + rcx*8]
    syscall
    ; Newline
    call write_nl
    pop rcx
    inc rcx
    jmp .hn_list_loop

.hn_error:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_nick]
    mov rdx, err_nick_len
    syscall
    call log_write_buf
.hn_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret

; :gnick handler (same structure as :nick but uses gnick arrays)
handle_gnick:
    push rbx
    push r12
    mov r12, rdi

    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hg_list
    mov qword [config_dirty], 1

    cmp byte [rdi], '-'
    je .hg_delete

    ; name = value
    mov rdi, [r12 + 8]
    mov rsi, [r12 + 16]
    test rsi, rsi
    jz .hg_done
    cmp byte [rsi], '='
    jne .hg_done
    mov rsi, [r12 + 24]
    test rsi, rsi
    jz .hg_done
    push rdi
    lea rbx, [nick_expand_buf]
    mov rcx, 3
.hg_build_val:
    mov rsi, [r12 + rcx*8]
    test rsi, rsi
    jz .hg_val_built
    cmp rcx, 3
    je .hg_no_space
    mov byte [rbx], ' '
    inc rbx
.hg_no_space:
.hg_copy_varg:
    mov al, [rsi]
    test al, al
    jz .hg_varg_done
    mov [rbx], al
    inc rsi
    inc rbx
    jmp .hg_copy_varg
.hg_varg_done:
    inc rcx
    jmp .hg_build_val
.hg_val_built:
    mov byte [rbx], 0
    pop rdi
    lea rsi, [nick_expand_buf]
    call config_add_gnick
    jmp .hg_done

.hg_delete:
    lea rdi, [rdi + 1]
    xor ecx, ecx
.hg_del_search:
    cmp rcx, [gnick_count]
    jge .hg_done
    push rcx
    mov rsi, [gnick_names + rcx*8]
    call strcmp
    pop rcx
    test rax, rax
    jz .hg_del_found
    mov rdi, [r12 + 8]
    inc rdi
    inc rcx
    jmp .hg_del_search
.hg_del_found:
    mov rdx, [gnick_count]
    dec rdx
    mov [gnick_count], rdx
.hg_del_shift:
    cmp rcx, rdx
    jge .hg_done
    mov rax, [gnick_names + rcx*8 + 8]
    mov [gnick_names + rcx*8], rax
    mov rax, [gnick_values + rcx*8 + 8]
    mov [gnick_values + rcx*8], rax
    inc rcx
    jmp .hg_del_shift

.hg_list:
    xor ecx, ecx
.hg_list_loop:
    cmp rcx, [gnick_count]
    jge .hg_done
    push rcx
    mov rsi, [gnick_names + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [gnick_names + rcx*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    mov rcx, [rsp]
    mov rsi, [gnick_values + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [gnick_values + rcx*8]
    syscall
    call write_nl
    pop rcx
    inc rcx
    jmp .hg_list_loop

.hg_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret

; :version
; :abbrev handler (same structure as :nick but uses abbrev arrays)
handle_abbrev:
    push rbx
    push r12
    mov r12, rdi

    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hab_list
    mov qword [config_dirty], 1

    cmp byte [rdi], '-'
    je .hab_delete

    ; name = value
    mov rdi, [r12 + 8]
    mov rsi, [r12 + 16]
    test rsi, rsi
    jz .hab_error
    cmp byte [rsi], '='
    jne .hab_error
    mov rsi, [r12 + 24]
    test rsi, rsi
    jz .hab_error
    push rdi
    lea rbx, [nick_expand_buf]
    mov rcx, 3
.hab_build_val:
    mov rsi, [r12 + rcx*8]
    test rsi, rsi
    jz .hab_val_built
    cmp rcx, 3
    je .hab_no_space
    mov byte [rbx], ' '
    inc rbx
.hab_no_space:
.hab_copy_varg:
    mov al, [rsi]
    test al, al
    jz .hab_varg_done
    mov [rbx], al
    inc rsi
    inc rbx
    jmp .hab_copy_varg
.hab_varg_done:
    inc rcx
    jmp .hab_build_val
.hab_val_built:
    mov byte [rbx], 0
    pop rdi
    lea rsi, [nick_expand_buf]
    call config_add_abbrev
    jmp .hab_done

.hab_delete:
    lea rdi, [rdi + 1]
    xor ecx, ecx
.hab_del_search:
    cmp rcx, [abbrev_count]
    jge .hab_done
    push rcx
    mov rsi, [abbrev_names + rcx*8]
    call strcmp
    pop rcx
    test rax, rax
    jz .hab_del_found
    mov rdi, [r12 + 8]
    inc rdi
    inc rcx
    jmp .hab_del_search
.hab_del_found:
    mov rdx, [abbrev_count]
    dec rdx
    mov [abbrev_count], rdx
.hab_del_shift:
    cmp rcx, rdx
    jge .hab_done
    mov rax, [abbrev_names + rcx*8 + 8]
    mov [abbrev_names + rcx*8], rax
    mov rax, [abbrev_values + rcx*8 + 8]
    mov [abbrev_values + rcx*8], rax
    inc rcx
    jmp .hab_del_shift

.hab_list:
    xor ecx, ecx
.hab_list_loop:
    cmp rcx, [abbrev_count]
    jge .hab_done
    push rcx
    mov rsi, [abbrev_names + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [abbrev_names + rcx*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    mov rcx, [rsp]
    mov rsi, [abbrev_values + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [abbrev_values + rcx*8]
    syscall
    call write_nl
    pop rcx
    inc rcx
    jmp .hab_list_loop

.hab_error:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.hab_usage]
    mov rdx, .hab_usage_len
    syscall
    call log_write_buf
.hab_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret
.hab_usage: db "usage: :abbrev [name = value | -name]", 10
.hab_usage_len equ $ - .hab_usage

handle_info:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [info_text]
    mov rdx, info_text_len
    syscall
    mov qword [last_status], 0
    ret

; :save
; :rehash - rebuild PATH executable cache
handle_rehash:
    call init_exe_cache
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hr_msg]
    mov rdx, .hr_msg_len
    syscall
    mov qword [last_status], 0
    ret
.hr_msg: db "PATH cache rebuilt", 10
.hr_msg_len equ $ - .hr_msg

handle_save:
    mov qword [config_dirty], 1
    call save_config
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hs_msg]
    mov rdx, .hs_msg_len
    syscall
    mov qword [last_status], 0
    ret
.hs_msg: db "Config saved", 10
.hs_msg_len equ $ - .hs_msg

; :backup [name] - backup ~/.barerc and ~/.bare_history
; Default suffix is ".bak", with arg it's ".<name>"
handle_backup:
    push rbx
    push r12
    push r13
    mov r12, rdi             ; argv array

    ; Save config first
    call save_config
    call save_history

    ; Get suffix: argv[1] or "bak"
    mov rdi, [r12 + 8]
    test rdi, rdi
    jnz .hb_have_name
    lea rdi, [hbr_default_suffix]
.hb_have_name:
    mov r13, rdi             ; suffix

    ; Copy config: config_path -> config_path.suffix
    lea rdi, [config_path]
    lea rsi, [path_buf]
    call hbr_copy_path
    lea rdi, [path_buf]
    call hbr_append_suffix
    lea rdi, [config_path]
    lea rsi, [path_buf]
    call hbr_copy_file
    test rax, rax
    js .hb_error

    ; Copy history: hist_path -> hist_path.suffix
    lea rdi, [hist_path]
    lea rsi, [path_buf]
    call hbr_copy_path
    lea rdi, [path_buf]
    call hbr_append_suffix
    lea rdi, [hist_path]
    lea rsi, [path_buf]
    call hbr_copy_file
    test rax, rax
    js .hb_error

    ; Print success
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [hb_ok_msg]
    mov rdx, hb_ok_len
    syscall
    ; Print suffix name
    mov rdi, r13
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rsi, r13
    syscall
    call write_nl
    mov qword [last_status], 0
    jmp .hb_done
.hb_error:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [hb_err_msg]
    mov rdx, hb_err_len
    syscall
    mov qword [last_status], 1
.hb_done:
    pop r13
    pop r12
    pop rbx
    ret
hbr_default_suffix: db "bak", 0
hb_ok_msg: db "Backed up to .", 0
hb_ok_len equ $ - hb_ok_msg
hb_err_msg: db "bare: backup failed", 10, 0
hb_err_len equ 20

; :restore [name] - restore ~/.barerc and ~/.bare_history from backup
handle_restore:
    push rbx
    push r12
    push r13
    mov r12, rdi             ; argv array

    ; Get suffix: argv[1] or "bak"
    mov rdi, [r12 + 8]
    test rdi, rdi
    jnz .hr_have_name
    lea rdi, [hbr_default_suffix]
.hr_have_name:
    mov r13, rdi             ; suffix

    ; Copy config: config_path.suffix -> config_path
    lea rdi, [config_path]
    lea rsi, [path_buf]
    call hbr_copy_path
    lea rdi, [path_buf]
    call hbr_append_suffix
    lea rdi, [path_buf]
    lea rsi, [config_path]
    call hbr_copy_file
    test rax, rax
    js .hr_error

    ; Copy history: hist_path.suffix -> hist_path
    lea rdi, [hist_path]
    lea rsi, [path_buf]
    call hbr_copy_path
    lea rdi, [path_buf]
    call hbr_append_suffix
    lea rdi, [path_buf]
    lea rsi, [hist_path]
    call hbr_copy_file
    test rax, rax
    js .hr_error

    ; Reload config and history
    call load_config
    call load_history

    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hr_ok_msg]
    mov rdx, .hr_ok_len
    syscall
    mov rdi, r13
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rsi, r13
    syscall
    call write_nl
    mov qword [last_status], 0
    jmp .hr_done
.hr_error:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hr_err_msg]
    mov rdx, .hr_err_len
    syscall
    mov qword [last_status], 1
.hr_done:
    pop r13
    pop r12
    pop rbx
    ret
.hr_ok_msg: db "Restored from .", 0
.hr_ok_len equ $ - .hr_ok_msg
.hr_err_msg: db "bare: restore failed (backup not found?)", 10, 0
.hr_err_len equ 41

; Helper: copy path string from [rdi] to [rsi]
hbr_copy_path:
    push rdi
    mov rdi, rsi
    mov rsi, [rsp]
    call strcpy_rsi_rdi
    pop rdi
    ret

; Helper: append ".suffix" to path at [rdi], using r13 as suffix
hbr_append_suffix:
    push rdi
    call strlen
    pop rdi
    add rdi, rax
    mov byte [rdi], '.'
    inc rdi
    mov rsi, r13
.hbr_as_copy:
    mov al, [rsi]
    mov [rdi], al
    test al, al
    jz .hbr_as_done
    inc rsi
    inc rdi
    jmp .hbr_as_copy
.hbr_as_done:
    ret

; Helper: copy file [rdi] -> [rsi] using read/write loop
; Returns rax=0 on success, rax=-1 on failure
hbr_copy_file:
    push rbx
    push r14
    push r15
    mov r14, rdi             ; source path
    mov r15, rsi             ; dest path

    ; Open source
    mov rax, SYS_OPEN
    mov rdi, r14
    xor esi, esi             ; O_RDONLY
    xor edx, edx
    syscall
    test rax, rax
    js .hbr_cf_fail
    mov rbx, rax             ; source fd

    ; Open dest (create/truncate)
    mov rax, SYS_OPEN
    mov rdi, r15
    mov esi, O_WRONLY | O_CREAT | O_TRUNC
    mov edx, 0o644
    syscall
    test rax, rax
    js .hbr_cf_close_src
    mov r14, rax             ; dest fd

    ; Read/write loop using expand_buf
.hbr_cf_loop:
    mov rax, SYS_READ
    mov rdi, rbx
    lea rsi, [expand_buf]
    mov rdx, 4096
    syscall
    test rax, rax
    jle .hbr_cf_done

    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r14
    lea rsi, [expand_buf]
    syscall
    jmp .hbr_cf_loop

.hbr_cf_done:
    mov rax, SYS_CLOSE
    mov rdi, r14
    syscall
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    xor eax, eax
    pop r15
    pop r14
    pop rbx
    ret

.hbr_cf_close_src:
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
.hbr_cf_fail:
    mov rax, -1
    pop r15
    pop r14
    pop rbx
    ret

handle_version:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [version_str]
    mov rdx, version_str_len
    syscall
    mov qword [last_status], 0
    ret

; :help
handle_help:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.help_text]
    mov rdx, .help_text_len
    syscall
    mov qword [last_status], 0
    ret
.help_text:
    db "bare shell commands:", 10
    db "  :nick [name = val | -name]      Aliases", 10
    db "  :gnick [name = val | -name]     Global aliases", 10
    db "  :abbrev [name = val | -name]    Abbreviations", 10
    db "  :bm [name [path] [#tags]]       Bookmarks (:bm ?tag to search)", 10
    db "  NAME?                           Inline help (s? show? gs? home? :nick?)", 10
    db "  :dirs                           Directory history (cd N to jump)", 10
    db "  :theme [name]                   Color themes (6 built-in)", 10
    db "  :config [key [value]]           View/set config", 10
    db "  :save                           Save config now", 10
    db "  :backup [name] / :restore       Backup/restore config+history", 10
    db "  :rehash                         Rebuild PATH cache", 10
    db "  :reload                         Reload ~/.barerc", 10
    db "  :calc expr                      Calculator (+, -, *, /, %)", 10
    db "  :stats                          Command frequency stats", 10
    db "  :validate pattern = action      Safety rules (warn/confirm/block)", 10
    db "  :save_session / :load_session   Session management", 10
    db "  :jobs / :fg [N] / :bg [N]       Job control", 10
    db "  :env [VAR]                      Environment variables", 10
    db "  :info / :version / :help        Shell information", 10
    db 10
    db "  Builtins: cd, pwd, exit, export, unset, history, pushd, popd, time", 10
    db "  Expansion: ~, $VAR, $(cmd), {a,b,c}, **, !!, <<<", 10
    db 10
    db "  Ctrl-R=search  Ctrl-L=clear  Ctrl-A/E=home/end  Ctrl-C=cancel", 10
    db "  Ctrl-K=kill    Ctrl-U=clear  Ctrl-W=del-word    Ctrl-Z=suspend", 10
    db "  Ctrl-G=editor  Ctrl-Y=copy   Alt-F/B=word-jump  Ctrl-Left/Right", 10
    db 10
.help_text_len equ $ - .help_text

; :reload
handle_reload:
    call load_config
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.reload_msg]
    mov rdx, .reload_msg_len
    syscall
    mov qword [last_status], 0
    ret
.reload_msg: db "Config reloaded", 10
.reload_msg_len equ $ - .reload_msg

; :bm handler
handle_bm:
    push rbx
    push r12
    mov r12, rdi            ; argv array

    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hbm_list
    mov qword [config_dirty], 1

    ; Check for -name (delete)
    cmp byte [rdi], '-'
    je .hbm_delete

    ; Check for ?tag (search)
    cmp byte [rdi], '?'
    je .hbm_search

    ; :bm name [path] [#tags]
    mov rdi, [r12 + 8]      ; name
    mov rsi, [r12 + 16]     ; path (optional)
    test rsi, rsi
    jnz .hbm_add_with_path
    ; No path: use cwd
    lea rsi, [cwd_buf]
.hbm_add_with_path:
    call config_add_bookmark
    jmp .hbm_done

.hbm_delete:
    lea rdi, [rdi + 1]      ; skip '-'
    xor ecx, ecx
.hbm_del_search:
    cmp rcx, [bm_count]
    jge .hbm_done
    push rcx
    mov rsi, [bm_names + rcx*8]
    call strcmp
    pop rcx
    test rax, rax
    jz .hbm_del_found
    mov rdi, [r12 + 8]
    inc rdi
    inc rcx
    jmp .hbm_del_search
.hbm_del_found:
    mov rdx, [bm_count]
    dec rdx
    mov [bm_count], rdx
.hbm_del_shift:
    cmp rcx, rdx
    jge .hbm_done
    mov rax, [bm_names + rcx*8 + 8]
    mov [bm_names + rcx*8], rax
    mov rax, [bm_paths + rcx*8 + 8]
    mov [bm_paths + rcx*8], rax
    mov rax, [bm_tags + rcx*8 + 8]
    mov [bm_tags + rcx*8], rax
    inc rcx
    jmp .hbm_del_shift

.hbm_search:
    ; Search by tag
    lea rbx, [rdi + 1]      ; tag to search for (skip '?')
    xor ecx, ecx
.hbm_tag_loop:
    cmp rcx, [bm_count]
    jge .hbm_done
    mov rsi, [bm_tags + rcx*8]
    test rsi, rsi
    jz .hbm_tag_next
    ; Simple substring search for tag in tag string
    push rcx
    mov rdi, rsi
    mov rsi, rbx
    call strstr_simple
    pop rcx
    test rax, rax
    jz .hbm_tag_next
    ; Found, print it
    push rcx
    jmp .hbm_print_entry
.hbm_tag_next:
    inc rcx
    jmp .hbm_tag_loop

.hbm_list:
    xor ecx, ecx
.hbm_list_loop:
    cmp rcx, [bm_count]
    jge .hbm_done
    push rcx
.hbm_print_entry:
    ; Print name
    mov rsi, [bm_names + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [bm_names + rcx*8]
    syscall
    ; Print " -> "
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    ; Print path
    mov rcx, [rsp]
    mov rsi, [bm_paths + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [bm_paths + rcx*8]
    syscall
    ; Print tags if any
    mov rcx, [rsp]
    mov rsi, [bm_tags + rcx*8]
    test rsi, rsi
    jz .hbm_no_tags
    mov rdi, rsi
    call strlen
    test rax, rax
    jz .hbm_no_tags
    push rcx
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [space_char]
    push rdx
    mov rdx, 1
    syscall
    pop rdx
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [bm_tags + rcx*8]
    syscall
    mov rcx, [rsp]
.hbm_no_tags:
    call write_nl
    pop rcx
    inc rcx
    jmp .hbm_list_loop

.hbm_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret

; Simple substring search: rdi = haystack, rsi = needle
; Returns rax = pointer to match or 0
strstr_simple:
    push rbx
    push r12
    mov rbx, rdi            ; haystack
    mov r12, rsi            ; needle
.ss_outer:
    cmp byte [rbx], 0
    je .ss_not_found
    mov rdi, rbx
    mov rsi, r12
.ss_inner:
    cmp byte [rsi], 0
    je .ss_found
    mov al, [rdi]
    test al, al
    jz .ss_not_found
    cmp al, [rsi]
    jne .ss_next
    inc rdi
    inc rsi
    jmp .ss_inner
.ss_next:
    inc rbx
    jmp .ss_outer
.ss_found:
    mov rax, rbx
    pop r12
    pop rbx
    ret
.ss_not_found:
    xor eax, eax
    pop r12
    pop rbx
    ret

; :dirs handler
handle_dirs:
    xor ecx, ecx
.hd_loop:
    cmp rcx, [dir_hist_count]
    jge .hd_done
    push rcx
    ; Print index
    mov rax, rcx
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [space_char]
    mov rdx, 1
    syscall
    ; Print path
    mov rcx, [rsp]
    mov rsi, [dir_history + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [dir_history + rcx*8]
    syscall
    call write_nl
    pop rcx
    inc rcx
    jmp .hd_loop
.hd_done:
    mov qword [last_status], 0
    ret

; :rmhistory handler
handle_rmhistory:
    mov qword [hist_count], 0
    mov qword [hist_pos], 0
    mov qword [hist_persisted], 0
    mov byte [hist_dirty], 0
    ; Empty the file too: it used to clear only this shell's memory, and
    ; the file (now appended on every command) kept everything.
    cmp byte [hist_path], 0
    je .rmh_said
    mov eax, SYS_OPEN
    lea rdi, [hist_path]
    mov esi, O_WRONLY | O_TRUNC
    xor edx, edx
    syscall
    test eax, eax
    js .rmh_said
    mov edi, eax
    mov eax, SYS_CLOSE
    syscall
.rmh_said:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.rmh_msg]
    mov rdx, .rmh_msg_len
    syscall
    mov qword [last_status], 0
    ret
.rmh_msg: db "History cleared", 10
.rmh_msg_len equ $ - .rmh_msg

; pushd handler
handle_pushd:
    push r12
    mov r12, rdi            ; argv array

    ; Push current dir onto stack
    mov rax, [dir_stack_count]
    cmp rax, 32
    jge .hpd_full
    ; Store cwd
    lea rdi, [cwd_buf]
    call strlen
    ; Copy cwd to dir_stack_storage
    lea rsi, [cwd_buf]
    ; Find end of storage
    lea rdi, [dir_stack_storage]
    mov rcx, [dir_stack_count]
    test rcx, rcx
    jz .hpd_store
    mov rdi, [dir_stack + rcx*8 - 8]
    call strlen
    add rdi, rax
    inc rdi
.hpd_store:
    mov rax, [dir_stack_count]
    mov [dir_stack + rax*8], rdi
    lea rsi, [cwd_buf]
.hpd_copy:
    mov cl, [rsi]
    mov [rdi], cl
    test cl, cl
    jz .hpd_stored
    inc rsi
    inc rdi
    jmp .hpd_copy
.hpd_stored:
    inc qword [dir_stack_count]

    ; cd to argument (or HOME if none)
    mov rdi, [r12 + 8]
    test rdi, rdi
    jnz .hpd_cd
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .hpd_done
    mov rdi, rax
.hpd_cd:
    call chdir_logical
    test rax, rax
    js .hpd_err
    call cwd_changed
    call add_dir_history
    ; Print new dir
    lea rdi, [cwd_buf]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [cwd_buf]
    syscall
    call write_nl
    mov qword [last_status], 0
    jmp .hpd_done
.hpd_err:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_cd]
    mov rdx, err_cd_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
    jmp .hpd_done
.hpd_full:
    ; Stack full, just cd
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hpd_done
    mov rax, SYS_CHDIR
    syscall
    call update_cwd
.hpd_done:
    pop r12
    ret

; popd handler
handle_popd:
    mov rax, [dir_stack_count]
    test rax, rax
    jz .hpopd_empty
    dec rax
    mov [dir_stack_count], rax
    mov rdi, [dir_stack + rax*8]
    call chdir_logical
    test rax, rax
    js .hpopd_err
    call cwd_changed
    call add_dir_history
    lea rdi, [cwd_buf]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [cwd_buf]
    syscall
    call write_nl
    mov qword [last_status], 0
    ret
.hpopd_empty:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.popd_empty_msg]
    mov rdx, .popd_empty_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
    ret
.popd_empty_msg: db "bare: popd: directory stack empty", 10
.popd_empty_len equ $ - .popd_empty_msg
.hpopd_err:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [err_cd]
    mov rdx, err_cd_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
    ret

; Add to directory history (called on cd)
add_dir_history:
    push rbx
    push r12

    ; Check if storage has room (leave 256 bytes margin)
    mov rax, [dir_hist_pos]
    cmp rax, 7936
    jge .adh_done            ; storage full, skip

    mov rax, [dir_hist_count]
    cmp rax, MAX_DIR_HISTORY
    jl .adh_ok
    ; Full: shift pointers down, reuse storage (don't reclaim, just drop oldest pointer)
    xor ecx, ecx
.adh_shift:
    mov rdx, rcx
    inc rdx
    cmp rdx, MAX_DIR_HISTORY
    jge .adh_shifted
    mov rbx, [dir_history + rdx*8]
    mov [dir_history + rcx*8], rbx
    inc rcx
    jmp .adh_shift
.adh_shifted:
    dec qword [dir_hist_count]
    mov rax, [dir_hist_count]
.adh_ok:
    ; Store cwd at current storage position
    lea rdi, [dir_hist_storage]
    add rdi, [dir_hist_pos]
    mov [dir_history + rax*8], rdi
    lea rsi, [cwd_buf]
    xor r12d, r12d             ; byte counter
.adh_copy:
    mov cl, [rsi]
    mov [rdi], cl
    inc r12
    test cl, cl
    jz .adh_stored
    inc rsi
    inc rdi
    jmp .adh_copy
.adh_stored:
    add [dir_hist_pos], r12  ; advance position past string + null
    inc qword [dir_hist_count]
.adh_done:
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Find history entry matching search_buf (substring match, reverse order)
; Skips rs_skip_count matches for Ctrl-R cycling
; Returns: rax = pointer to matching history string, or 0
; ══════════════════════════════════════════════════════════════════════
find_reverse_match:
    push rbx
    push r12
    push r13

    mov rax, [search_len]
    test rax, rax
    jz .frm_none             ; empty search, no match

    mov r12, [hist_count]
    dec r12                  ; start from most recent
    xor r13d, r13d             ; matches skipped so far

.frm_loop:
    test r12, r12
    js .frm_none             ; exhausted history

    mov rdi, [hist_lines + r12*8]
    test rdi, rdi
    jz .frm_next

    ; Substring search: search_buf in hist_lines[r12]
    lea rsi, [search_buf]
    call strstr_simple
    test rax, rax
    jz .frm_next

    ; Found a match, check if we should skip it
    cmp r13, [rs_skip_count]
    jge .frm_found
    inc r13
.frm_next:
    dec r12
    jmp .frm_loop

.frm_found:
    mov rax, [hist_lines + r12*8]
    pop r13
    pop r12
    pop rbx
    ret

.frm_none:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Find history suggestion for current line_buf (prefix match)
; Returns: rax = pointer to remainder (past the prefix), rdx = length
;          or rax = 0 if no match
; ══════════════════════════════════════════════════════════════════════
find_history_suggestion:
    push rbx
    push r12
    push r13

    mov r12, [line_len]
    test r12, r12
    jz .fhs_none             ; empty line, no suggestion

    ; Search history from most recent backwards
    mov r13, [hist_count]
    dec r13

.fhs_loop:
    test r13, r13
    js .fhs_none

    mov rdi, [hist_lines + r13*8]
    test rdi, rdi
    jz .fhs_next

    ; Check if this entry starts with line_buf content
    lea rsi, [line_buf]
    xor ecx, ecx
.fhs_prefix_cmp:
    cmp rcx, r12
    jge .fhs_prefix_match
    movzx eax, byte [rsi + rcx]
    cmp al, [rdi + rcx]
    jne .fhs_next
    inc rcx
    jmp .fhs_prefix_cmp

.fhs_prefix_match:
    ; Match found - check it's not identical to current input
    cmp byte [rdi + r12], 0
    je .fhs_next             ; same string, skip

    ; Return pointer to remainder
    lea rax, [rdi + r12]     ; start of suggestion (past prefix)
    ; Calculate length of remainder
    push rax
    mov rdi, rax
    call strlen
    mov rdx, rax             ; length of suggestion
    pop rax
    pop r13
    pop r12
    pop rbx
    ret

.fhs_next:
    dec r13
    jmp .fhs_loop

.fhs_none:
    xor eax, eax
    xor edx, edx
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; History expansion: !!, !N, !-N
; Scans line_buf for ! patterns and replaces with history entries
; ══════════════════════════════════════════════════════════════════════
expand_history:
    push rbx
    push r12
    push r13
    push r14

    lea rsi, [line_buf]
    lea rdi, [expand_buf]
    xor r12d, r12d            ; output position
    mov r14, EXPAND_MAX

.eh_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .eh_done

    ; Skip single-quoted strings
    cmp al, 0x27
    je .eh_single_quote

    ; Check for !
    cmp al, '!'
    jne .eh_copy

    ; Check what follows !
    movzx ecx, byte [rsi + 1]

    ; !! = last command
    cmp cl, '!'
    je .eh_bang_bang

    ; !- = relative (negative offset)
    cmp cl, '-'
    je .eh_bang_minus

    ; !N = absolute index (digit)
    cmp cl, '0'
    jl .eh_copy              ; not a pattern, copy ! literally
    cmp cl, '9'
    jg .eh_copy
    jmp .eh_bang_num

.eh_bang_bang:
    ; Replace !! with last command
    add rsi, 2              ; skip !!
    mov rax, [hist_count]
    test rax, rax
    jz .eh_loop             ; no history
    ; expand_history runs BEFORE add_history, so last cmd is at count-1
    dec rax
    js .eh_loop
    mov rcx, [hist_lines + rax*8]
    test rcx, rcx
    jz .eh_loop
    jmp .eh_splice

.eh_bang_minus:
    ; !-N = Nth from end
    add rsi, 2              ; skip !-
    ; Parse number
    xor eax, eax
.eh_bm_parse:
    movzx ecx, byte [rsi]
    sub cl, '0'
    js .eh_bm_got_num
    cmp cl, 9
    ja .eh_bm_got_num
    imul rax, 10
    movzx ecx, cl
    add rax, rcx
    inc rsi
    jmp .eh_bm_parse
.eh_bm_got_num:
    ; Index = hist_count - N (expand runs before add_history)
    mov rcx, [hist_count]
    sub rcx, rax
    js .eh_loop
    mov rcx, [hist_lines + rcx*8]
    test rcx, rcx
    jz .eh_loop
    jmp .eh_splice

.eh_bang_num:
    ; !N = absolute history number (1-based)
    inc rsi                 ; skip !
    xor eax, eax
.eh_bn_parse:
    movzx ecx, byte [rsi]
    sub cl, '0'
    js .eh_bn_got_num
    cmp cl, 9
    ja .eh_bn_got_num
    imul rax, 10
    movzx ecx, cl
    add rax, rcx
    inc rsi
    jmp .eh_bn_parse
.eh_bn_got_num:
    ; Convert 1-based to 0-based
    dec rax
    js .eh_loop
    cmp rax, [hist_count]
    jge .eh_loop
    mov rcx, [hist_lines + rax*8]
    test rcx, rcx
    jz .eh_loop
    jmp .eh_splice

.eh_splice:
    ; rcx = pointer to history string, copy to output
.eh_splice_copy:
    movzx eax, byte [rcx]
    test al, al
    jz .eh_loop
    cmp r12, r14
    jge .eh_done
    mov [rdi + r12], al
    inc r12
    inc rcx
    jmp .eh_splice_copy

.eh_single_quote:
    ; Copy including quotes, no expansion
    cmp r12, r14
    jge .eh_done
    mov [rdi + r12], al
    inc r12
    inc rsi
.eh_sq_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .eh_done
    cmp r12, r14
    jge .eh_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    cmp al, 0x27
    je .eh_loop
    jmp .eh_sq_loop

.eh_copy:
    cmp r12, r14
    jge .eh_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    jmp .eh_loop

.eh_done:
    mov byte [rdi + r12], 0
    ; Copy back to line_buf
    lea rsi, [expand_buf]
    lea rdi, [line_buf]
    xor ecx, ecx
.eh_copyback:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .eh_copyback_done
    inc rcx
    jmp .eh_copyback
.eh_copyback_done:
    mov [line_len], rcx

    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Command substitution: $(cmd)
; Scans line_buf for $(...), executes cmd, replaces with output
; ══════════════════════════════════════════════════════════════════════
expand_cmd_subst:
    push rbx
    push r12
    push r13
    push r14
    push r15

    lea rsi, [line_buf]
    lea rdi, [subst_buf]
    xor r12d, r12d            ; output position
    mov r14, EXPAND_MAX
    mov byte [ecs_in_dq], 0

.ecs_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .ecs_done

    ; \c is kept as is: \$(date) is text
    cmp al, '\'
    je .ecs_escape
    cmp al, '"'
    jne .ecs_not_dq
    xor byte [ecs_in_dq], 1
    jmp .ecs_copy
.ecs_not_dq:
    ; Skip single-quoted strings (a ' inside "..." is just a character)
    cmp byte [ecs_in_dq], 0
    jne .ecs_check_subst
    cmp al, 0x27
    je .ecs_single_quote
.ecs_check_subst:

    ; Check for $(
    cmp al, '$'
    jne .ecs_copy
    cmp byte [rsi + 1], '('
    jne .ecs_copy

    ; Found $(, find matching )
    add rsi, 2              ; skip $(
    mov r13, rsi            ; start of command
    xor r15d, r15d            ; paren depth
    inc r15                 ; depth = 1
.ecs_find_close:
    cmp byte [rsi], 0
    je .ecs_copy_dollar     ; unterminated, copy literally
    cmp byte [rsi], '('
    je .ecs_inc_depth
    cmp byte [rsi], ')'
    je .ecs_dec_depth
    inc rsi
    jmp .ecs_find_close
.ecs_inc_depth:
    inc r15
    inc rsi
    jmp .ecs_find_close
.ecs_dec_depth:
    dec r15
    jnz .ecs_not_closing
    ; Found matching )
    mov byte [rsi], 0       ; null-terminate command
    inc rsi                 ; skip past )
    push rsi                ; save position after )
    push rdi                ; save output buffer

    ; Execute command and capture output
    ; Create pipe
    sub rsp, 8              ; alignment
    mov rax, SYS_PIPE
    lea rdi, [pipe_fds]
    syscall
    test rax, rax
    jnz .ecs_pipe_fail

    ; Fork
    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .ecs_child
    js .ecs_pipe_fail

    ; Parent: close write end, read from pipe
    mov rbx, rax            ; child pid
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall

    ; Read output into subst_tmp
    lea r15, [subst_tmp]
    xor r13d, r13d            ; bytes read total
.ecs_read_loop:
    mov rax, SYS_READ
    mov edi, [pipe_fds]
    lea rsi, [subst_tmp + r13]
    mov rdx, SUBST_CAP
    sub rdx, r13
    jle .ecs_read_done
    syscall
    cmp rax, -4               ; EINTR: a signal here would otherwise cut
    je .ecs_read_loop         ; the substitution output short
    test rax, rax
    jle .ecs_read_done
    add r13, rax
    jmp .ecs_read_loop
.ecs_read_done:
    mov byte [subst_tmp + r13], 0

    ; Close read end
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall

    ; Wait for child
    sub rsp, 8
    mov rdi, rbx
    lea rsi, [rsp]
    xor edx, edx
    xor r10d, r10d
    call wait4_retry
    add rsp, 8

    ; Strip trailing newlines from output
    test r13, r13
    jz .ecs_splice_done
.ecs_strip_nl:
    dec r13
    js .ecs_splice_done
    cmp byte [subst_tmp + r13], 10
    je .ecs_strip_nl
    inc r13                 ; keep the non-newline char
.ecs_splice_done:
    mov byte [subst_tmp + r13], 0

    add rsp, 8              ; remove alignment padding
    pop rdi                 ; restore output buffer
    pop rsi                 ; restore input position

    ; Copy the output in escaped, so it stays text: a | ; > or quote in
    ; it used to become part of the command line.
    mov al, [ecs_in_dq]
    mov [esc_mode], al
    lea rcx, [subst_tmp]
    call put_escaped
    jmp .ecs_loop

.ecs_child:
    ; Child: redirect stdout to pipe write end
    mov rax, SYS_DUP2
    mov edi, [pipe_fds + 4]
    mov esi, 1
    syscall
    ; stderr stays on the terminal, as in bash: error text is not output
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall

    ; Execute the command via /bin/sh -c "cmd"
    ; Build argv: ["/bin/sh", "-c", cmd, NULL]
    sub rsp, 32
    lea rax, [.ecs_sh_path]
    mov [rsp], rax
    lea rax, [.ecs_sh_c]
    mov [rsp + 8], rax
    mov [rsp + 16], r13     ; command string
    mov qword [rsp + 24], 0

    mov rax, SYS_EXECVE
    lea rdi, [.ecs_sh_path]
    mov rsi, rsp
    lea rdx, [env_array]
    syscall
    ; If exec fails, exit
    mov rax, SYS_EXIT
    mov edi, 127
    syscall

.ecs_pipe_fail:
    add rsp, 8
    pop rdi
    pop rsi
    jmp .ecs_loop

.ecs_not_closing:
    inc rsi
    jmp .ecs_find_close

.ecs_copy_dollar:
    ; Unterminated $(, copy $( literally
    cmp r12, r14
    jge .ecs_done
    mov byte [rdi + r12], '$'
    inc r12
    lea rsi, [r13 - 1]      ; back to after $
    jmp .ecs_loop

.ecs_single_quote:
    cmp r12, r14
    jge .ecs_done
    mov [rdi + r12], al
    inc r12
    inc rsi
.ecs_sq_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .ecs_done
    cmp r12, r14
    jge .ecs_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    cmp al, 0x27
    je .ecs_loop
    jmp .ecs_sq_loop

.ecs_copy:
    cmp r12, r14
    jge .ecs_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    jmp .ecs_loop

.ecs_escape:
    lea rdx, [r12 + 1]
    cmp rdx, r14
    jge .ecs_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    movzx eax, byte [rsi]
    test al, al
    jz .ecs_done
    jmp .ecs_copy

.ecs_done:
    mov byte [rdi + r12], 0
    ; Copy back to line_buf
    lea rsi, [subst_buf]
    lea rdi, [line_buf]
    xor ecx, ecx
.ecs_copyback:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .ecs_cb_done
    inc rcx
    jmp .ecs_copyback
.ecs_cb_done:
    mov [line_len], rcx

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.ecs_sh_path: db "/bin/sh", 0
.ecs_sh_c: db "-c", 0

; ══════════════════════════════════════════════════════════════════════
; Brace expansion: prefix{a,b,c}suffix -> prefixasuffix prefixbsuffix prefixcsuffix
; Operates on line_buf, expands to brace_buf, copies back
; Only handles simple single-level braces (no nesting)
;
; Strategy: scan char by char, copying to output. When we find a valid
; {x,y,...} within a word, identify prefix/suffix boundaries, then emit
; each expansion. Uses subst_tmp to store prefix and suffix pointers.
; ══════════════════════════════════════════════════════════════════════
expand_braces:
    push rbx
    push r12
    push r13
    push r14
    push r15

    lea rsi, [line_buf]
    lea rdi, [brace_buf]
    xor r12d, r12d            ; output position

.eb_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .eb_done

    ; Skip single-quoted strings
    cmp al, 0x27
    je .eb_single_quote
    cmp al, '"'
    je .eb_double_quote

    ; Look for {
    cmp al, '{'
    jne .eb_copy

    ; Validate: must contain comma and closing }
    mov rcx, rsi
    inc rcx
    xor r15d, r15d
.eb_validate:
    cmp byte [rcx], 0
    je .eb_copy
    cmp byte [rcx], ','
    jne .eb_val_no_comma
    mov r15, 1
.eb_val_no_comma:
    cmp byte [rcx], '}'
    je .eb_val_end
    inc rcx
    jmp .eb_validate
.eb_val_end:
    test r15, r15
    jz .eb_copy              ; no comma, copy literally

    ; r13 = } position, rbx = { position
    mov r13, rcx
    mov rbx, rsi

    ; Find prefix start: walk back to space or line start
    mov r14, rbx
.eb_pfx_back:
    cmp r14, line_buf
    jle .eb_pfx_at_start
    dec r14
    cmp byte [r14], ' '
    je .eb_pfx_after_space
    cmp byte [r14], 9
    je .eb_pfx_after_space
    jmp .eb_pfx_back
.eb_pfx_after_space:
    inc r14
    jmp .eb_pfx_set
.eb_pfx_at_start:
    lea r14, [line_buf]
.eb_pfx_set:
    ; r14 = prefix start, rbx = { position

    ; Find suffix end: from } to space or end
    lea r15, [r13 + 1]      ; suffix start (after })
    mov rcx, r15
.eb_sfx_fwd:
    cmp byte [rcx], 0
    je .eb_sfx_set
    cmp byte [rcx], ' '
    je .eb_sfx_set
    cmp byte [rcx], 9
    je .eb_sfx_set
    inc rcx
    jmp .eb_sfx_fwd
.eb_sfx_set:
    ; rcx = suffix end (exclusive)
    ; Save suffix end for resuming after expansion
    mov [subst_tmp], rcx     ; borrow subst_tmp[0..7] for this pointer
    ; Save suffix start
    mov [subst_tmp + 8], r15

    ; Rewind output: undo prefix chars already copied
    mov rax, rbx
    sub rax, r14             ; prefix length
    sub r12, rax             ; rewind output

    ; Iterate through brace items
    lea rsi, [rbx + 1]      ; first item (after {)
    xor ecx, ecx            ; item counter (0 = first)

.eb_item:
    cmp rsi, r13
    jge .eb_items_done

    ; Space separator between items
    test ecx, ecx
    jz .eb_no_sep
    cmp r12, EXPAND_MAX
    jge .eb_items_done
    mov byte [rdi + r12], ' '
    inc r12
.eb_no_sep:
    inc ecx
    push rcx

    ; Emit prefix (r14 to rbx)
    mov rax, r14
.eb_emit_pfx:
    cmp rax, rbx
    jge .eb_emit_item
    cmp r12, EXPAND_MAX
    jge .eb_emit_item
    movzx edx, byte [rax]
    mov [rdi + r12], dl
    inc r12
    inc rax
    jmp .eb_emit_pfx

.eb_emit_item:
    ; Emit item chars (rsi to comma or })
.eb_emit_item_ch:
    cmp rsi, r13
    jge .eb_emit_sfx
    cmp byte [rsi], ','
    je .eb_emit_sfx
    cmp r12, EXPAND_MAX
    jge .eb_emit_sfx
    movzx edx, byte [rsi]
    mov [rdi + r12], dl
    inc r12
    inc rsi
    jmp .eb_emit_item_ch

.eb_emit_sfx:
    ; Skip comma if present
    cmp rsi, r13
    jge .eb_sfx_go
    inc rsi                  ; skip comma
.eb_sfx_go:
    ; Emit suffix (r15 to suffix_end)
    push rsi
    mov rsi, [subst_tmp + 8] ; suffix start
    mov rax, [subst_tmp]     ; suffix end
.eb_emit_sfx_ch:
    cmp rsi, rax
    jge .eb_sfx_done
    cmp r12, EXPAND_MAX
    jge .eb_sfx_done
    movzx edx, byte [rsi]
    mov [rdi + r12], dl
    inc r12
    inc rsi
    jmp .eb_emit_sfx_ch
.eb_sfx_done:
    pop rsi

    pop rcx
    jmp .eb_item

.eb_items_done:
    ; Resume scanning from suffix end
    mov rsi, [subst_tmp]
    jmp .eb_loop

.eb_single_quote:
    cmp r12, EXPAND_MAX
    jge .eb_done
    mov [rdi + r12], al
    inc r12
    inc rsi
.eb_sq:
    movzx eax, byte [rsi]
    test al, al
    jz .eb_done
    cmp r12, EXPAND_MAX
    jge .eb_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    cmp al, 0x27
    je .eb_loop
    jmp .eb_sq

.eb_double_quote:
    cmp r12, EXPAND_MAX
    jge .eb_done
    mov [rdi + r12], al
    inc r12
    inc rsi
.eb_dq:
    movzx eax, byte [rsi]
    test al, al
    jz .eb_done
    cmp r12, EXPAND_MAX
    jge .eb_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    cmp al, '"'
    je .eb_loop
    jmp .eb_dq

.eb_copy:
    cmp r12, EXPAND_MAX
    jge .eb_done
    mov [rdi + r12], al
    inc r12
    inc rsi
    jmp .eb_loop

.eb_done:
    mov byte [rdi + r12], 0
    ; Copy back to line_buf
    lea rsi, [brace_buf]
    lea rdi, [line_buf]
    xor ecx, ecx
.eb_cb:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .eb_cb_done
    inc rcx
    jmp .eb_cb
.eb_cb_done:
    mov [line_len], rcx

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Try to expand abbreviation at cursor position
; Called when space is pressed. Checks if the word before cursor matches
; an abbreviation, replaces it if so, adds space, redraws.
; Returns: rax = 1 if expanded, 0 if not
; ══════════════════════════════════════════════════════════════════════
try_expand_abbrev:
    push rbx
    ; NOTE: r12 is NOT saved - we intentionally update the caller's cursor
    push r13
    push r14

    cmp qword [abbrev_count], 0
    je .tea_no

    ; Find start of current word
    mov rax, r12
    dec rax
.tea_find_start:
    test rax, rax
    js .tea_at_start
    cmp byte [line_buf + rax], ' '
    je .tea_found_start
    dec rax
    jmp .tea_find_start
.tea_found_start:
    inc rax                  ; word starts AFTER the space we found
    jmp .tea_have_start
.tea_at_start:
    xor eax, eax             ; hit beginning of line, word starts at 0
.tea_have_start:
    mov r13, rax             ; word start index

    ; Extract word
    mov rcx, r12
    sub rcx, r13
    jz .tea_no
    cmp rcx, 250
    jg .tea_no

    ; Copy word to search_buf
    lea rsi, [line_buf + r13]
    lea rdi, [search_buf]
    mov rdx, rcx
    push rcx
.tea_copy_word:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec rdx
    jnz .tea_copy_word
    mov byte [rdi], 0
    pop rcx

    ; Search abbreviations
    xor r14d, r14d
.tea_search:
    cmp r14, [abbrev_count]
    jge .tea_no
    push r14
    lea rdi, [search_buf]
    mov rsi, [abbrev_names + r14*8]
    call strcmp
    pop r14
    test rax, rax
    jz .tea_found
    inc r14
    jmp .tea_search

.tea_found:
    ; Get expansion length
    mov rdi, [abbrev_values + r14*8]
    call strlen
    mov rcx, rax             ; expansion length

    ; Rebuild line in suggestion_buf
    lea rdi, [suggestion_buf]
    lea rsi, [line_buf]
    xor eax, eax
    ; Copy prefix (before word)
.tea_cp_pre:
    cmp rax, r13
    jge .tea_cp_exp
    movzx edx, byte [rsi + rax]
    mov [rdi + rax], dl
    inc rax
    jmp .tea_cp_pre
.tea_cp_exp:
    ; Copy expansion
    push rax
    mov rsi, [abbrev_values + r14*8]
    xor edx, edx
.tea_cp_exp_ch:
    cmp rdx, rcx
    jge .tea_cp_space
    movzx ebx, byte [rsi + rdx]
    mov [rdi + rax], bl
    inc rax
    inc rdx
    jmp .tea_cp_exp_ch
.tea_cp_space:
    mov byte [rdi + rax], ' '
    inc rax
    mov r12, rax             ; cursor after expansion + space
    ; Copy rest after original cursor
    lea rsi, [line_buf]
    mov rdx, [rsp]           ; saved rax (prefix end) from stack
    ; Actually need original r12 (cursor before expansion)
    pop rdx                  ; discard saved rax
    ; Rest starts at the old cursor position in original line
    push r12                 ; save new cursor
    mov r12, [line_len]      ; use original line_len
    mov rdx, rcx             ; expansion length (not needed here)
    ; The original word went from r13 to old-cursor
    ; old cursor = r13 + word_len. word_len is in search_buf
    lea rsi, [search_buf]
    push rax
    mov rdi, rsi
    call strlen
    mov rdx, rax             ; word length
    pop rax
    add rdx, r13             ; rdx = position after original word
    lea rsi, [line_buf]
.tea_cp_rest:
    cmp rdx, [line_len]
    jge .tea_cp_done
    movzx ebx, byte [rsi + rdx]
    mov [rdi + rax], bl
    inc rax
    inc rdx
    jmp .tea_cp_rest
.tea_cp_done:
    mov byte [rdi + rax], 0
    mov [line_len], rax
    pop r12                  ; restore new cursor

    ; Copy back to line_buf
    lea rsi, [suggestion_buf]
    lea rdi, [line_buf]
    xor ecx, ecx
.tea_cb:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .tea_cb_done
    inc rcx
    jmp .tea_cb
.tea_cb_done:
    call full_redraw
    mov rax, 1
    pop r14
    pop r13
    pop rbx
    ret

.tea_no:
    xor eax, eax
    pop r14
    pop r13
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Expand global nicks (gnicks) in line_buf
; Scans all tokens for gnick matches and replaces them
; ══════════════════════════════════════════════════════════════════════
expand_gnicks:
    push rbx
    push r12
    push r13
    push r14

    cmp qword [gnick_count], 0
    je .eg_done

    ; A colon line is a directive to bare itself, not a command line, so
    ; global aliases stay out of it. They match by substring, so a gnick
    ; named g rewrote the g in `:gnick g = new` (and in the word gnick)
    ; before the handler ever saw it: a gnick could not be redefined by
    ; name, and `:bm w = ~/work` lost its path the same way.
    cmp byte [line_buf], ':'
    je .eg_done

    ; Up to 3 expansion passes
    xor r14d, r14d
.eg_pass:
    cmp r14, 3
    jge .eg_done
    xor r13d, r13d             ; found-any flag

    xor r12d, r12d
.eg_nick_loop:
    cmp r12, [gnick_count]
    jge .eg_pass_done

    lea rdi, [line_buf]
    mov rsi, [gnick_names + r12*8]
    call strstr_simple
    test rax, rax
    jz .eg_next_nick

    ; Found match at rax
    push rax
    mov rdi, [gnick_names + r12*8]
    call strlen
    mov rbx, rax             ; name length
    mov rdi, [gnick_values + r12*8]
    call strlen
    mov rcx, rax             ; value length
    pop rax                  ; match position

    ; Build new line in suggestion_buf
    lea rdi, [suggestion_buf]
    lea rsi, [line_buf]
    mov rdx, rax
    sub rdx, rsi             ; prefix length
    push rdx
    push rcx
    xor ecx, ecx
    test rdx, rdx
    jz .eg_cp_val
.eg_cp_pre:
    cmp rcx, rdx
    jge .eg_cp_val
    movzx eax, byte [rsi + rcx]
    mov [rdi + rcx], al
    inc rcx
    jmp .eg_cp_pre
.eg_cp_val:
    pop rax                  ; value length
    pop rdx                  ; prefix length was in rcx, now rdx = output pos
    mov rcx, rdx             ; output position
    push rcx
    mov rsi, [gnick_values + r12*8]
    xor edx, edx
.eg_cv:
    cmp rdx, rax
    jge .eg_cp_suf
    movzx r8d, byte [rsi + rdx]
    mov [rdi + rcx], r8b
    inc rcx
    inc rdx
    jmp .eg_cv
.eg_cp_suf:
    pop rax                  ; original prefix length
    lea rsi, [line_buf + rax]
    add rsi, rbx             ; skip matched name
.eg_cs:
    movzx eax, byte [rsi]
    mov [rdi + rcx], al
    test al, al
    jz .eg_replace_done
    inc rsi
    inc rcx
    jmp .eg_cs
.eg_replace_done:
    lea rsi, [suggestion_buf]
    lea rdi, [line_buf]
    xor ecx, ecx
.eg_rcb:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .eg_rcb_done
    inc rcx
    jmp .eg_rcb
.eg_rcb_done:
    mov [line_len], rcx
    mov r13, 1

.eg_next_nick:
    inc r12
    jmp .eg_nick_loop

.eg_pass_done:
    test r13, r13
    jz .eg_done
    inc r14
    jmp .eg_pass

.eg_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Show command duration if above threshold
; Uses cmd_start_time and cmd_end_time (tv_sec, tv_nsec)
; ══════════════════════════════════════════════════════════════════════
show_cmd_duration:
    push rbx
    push r12

    mov rax, [slow_cmd_threshold]
    test rax, rax
    jz .scd_done              ; threshold = 0, disabled

    ; Calculate elapsed seconds
    mov rbx, [cmd_end_time]        ; end tv_sec
    sub rbx, [cmd_start_time]      ; start tv_sec
    ; Adjust for nanoseconds
    mov rcx, [cmd_end_time + 8]    ; end tv_nsec
    cmp rcx, [cmd_start_time + 8]
    jge .scd_no_borrow
    dec rbx
.scd_no_borrow:

    ; Compare with threshold
    cmp rbx, [slow_cmd_threshold]
    jl .scd_done

    ; Print "[bare] Command took Xs"
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.scd_prefix]
    mov rdx, .scd_prefix_len
    syscall

    ; Convert seconds to string
    mov rax, rbx
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall

    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.scd_suffix]
    mov rdx, .scd_suffix_len
    syscall

.scd_done:
    pop r12
    pop rbx
    ret

.scd_prefix: db 27, "[38;5;245m[bare] Command took "
.scd_prefix_len equ $ - .scd_prefix
.scd_suffix: db "s", 27, "[0m", 10
.scd_suffix_len equ $ - .scd_suffix

; ══════════════════════════════════════════════════════════════════════
; Job control
; ══════════════════════════════════════════════════════════════════════

; job_add — rdi = pid to wait for, rsi = command, edx = status (0
; running, 1 stopped), rcx = process group. Takes the first free slot,
; so numbers come back once their jobs are done. The command is cut to
; fit its slot; it used to be copied whole into a shared 4 KB buffer,
; and long commands wrote past it. Returns the 1-based job number in
; rax, 0 when all MAX_JOBS slots are busy.
job_add:
    push rbx
    xor ebx, ebx
.ja_find:
    cmp rbx, [job_count]
    jae .ja_append
    cmp qword [job_status + rbx*8], 2
    je .ja_use
    inc rbx
    jmp .ja_find
.ja_append:
    cmp rbx, MAX_JOBS
    jae .ja_full
    inc qword [job_count]
.ja_use:
    mov [job_pids + rbx*8], rdi
    mov [job_pgids + rbx*8], rcx
    mov [job_status + rbx*8], rdx
    mov rdi, rbx
    shl rdi, 7                     ; * JOB_CMD_MAX
    lea rax, [job_cmd_storage]
    add rdi, rax
    mov [job_cmds + rbx*8], rdi
    mov ecx, JOB_CMD_MAX - 1
.ja_copy:
    mov al, [rsi]
    test al, al
    jz .ja_end
    mov [rdi], al
    inc rsi
    inc rdi
    dec ecx
    jnz .ja_copy
.ja_end:
    mov byte [rdi], 0
    lea rax, [rbx + 1]
    pop rbx
    ret
.ja_full:
    xor eax, eax
    pop rbx
    ret

; tty_set_fg_pgrp: ioctl(0, TIOCSPGRP, &pgid). rdi = pgid.
; SIGTTOU is already ignored by bare so this won't suspend us.
tty_set_fg_pgrp:
    cmp qword [is_tty], 0
    je .tsfp_ret
    push rdi
    mov rax, SYS_IOCTL
    xor edi, edi             ; stdin
    mov esi, TIOCSPGRP
    mov rdx, rsp             ; pointer to pgid on stack
    syscall
    pop rdi
.tsfp_ret:
    ret

; tty_take_back: the terminal goes back to bare's own process group.
; The group is asked for, not taken to be bare's pid: started as a plain
; child (`sh -c 'bare; ...'`, script(1), su -c) bare sits in its parent's
; group. Naming its pid there failed, the terminal stayed with the dead
; command, and the next read of a key ended bare (v0.2.59).
tty_take_back:
    cmp qword [is_tty], 0
    je .ttb_ret
    mov rax, SYS_GETPGID
    xor edi, edi
    syscall
    mov rdi, rax
    call tty_set_fg_pgrp
.ttb_ret:
    ret

; :jobs - list all jobs
handle_jobs:
    push rbx
    push r12

    ; First, reap any finished background jobs
    call reap_jobs

    xor r12d, r12d
.hj_loop:
    cmp r12, [job_count]
    jge .hj_done
    ; Skip done jobs
    cmp qword [job_status + r12*8], 2
    je .hj_next

    ; Print [N] Status PID : cmd
    push r12
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hj_bracket_open]
    mov rdx, 1
    syscall
    mov r12, [rsp]
    mov rax, r12
    inc rax
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hj_bracket_close]
    mov rdx, 2
    syscall
    ; Status
    mov r12, [rsp]
    cmp qword [job_status + r12*8], 1
    je .hj_stopped
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hj_running]
    mov rdx, .hj_running_len
    syscall
    jmp .hj_pid
.hj_stopped:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hj_stopped_str]
    mov rdx, .hj_stopped_len
    syscall
.hj_pid:
    ; Print PID
    mov r12, [rsp]
    mov rax, [job_pids + r12*8]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    ; Print " : "
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hj_colon]
    mov rdx, 3
    syscall
    ; Print command
    mov r12, [rsp]
    mov rsi, [job_cmds + r12*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov r12, [rsp]
    mov rsi, [job_cmds + r12*8]
    syscall
    call write_nl
    pop r12
.hj_next:
    inc r12
    jmp .hj_loop
.hj_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret

.hj_bracket_open: db "["
.hj_bracket_close: db "] "
.hj_stopped_str: db "Stopped  "
.hj_stopped_len equ $ - .hj_stopped_str
.hj_running: db "Running  "
.hj_running_len equ $ - .hj_running
.hj_colon: db " : "

; :fg N - bring job to foreground
handle_fg:
    push rbx
    push r12
    mov r12, rdi             ; argv array

    mov rdi, [r12 + 8]       ; job number argument
    test rdi, rdi
    jz .hfg_last             ; no arg: use last job

    ; Parse job number
    call parse_int
    dec rax                   ; 1-based to 0-based
    jmp .hfg_resume
.hfg_last:
    mov rax, [job_count]
    dec rax
    test rax, rax
    js .hfg_no_job

.hfg_resume:
    cmp rax, [job_count]
    jae .hfg_no_job           ; unsigned: `:fg 0` gave -1 and read job -1
    cmp qword [job_status + rax*8], 2
    je .hfg_no_job            ; job already done

    mov rbx, rax              ; job index

    ; Hand the terminal to the job's group, then wake the whole group:
    ; a pipe's commands and a background job's command all live there.
    mov rdi, [job_pgids + rbx*8]
    call tty_set_fg_pgrp
    mov rdi, [job_pgids + rbx*8]
    neg rdi
    mov rax, SYS_KILL
    mov rsi, SIGCONT
    syscall
    mov qword [job_status + rbx*8], 0

    ; Wait for its last command (WUNTRACED so Ctrl-Z stops it again)
    sub rsp, 16
    mov qword [rsp], 0
    mov rdi, [job_pids + rbx*8]
    lea rsi, [rsp]
    mov edx, WUNTRACED
    xor r10d, r10d
    call wait4_retry

    ; Take the terminal back regardless of how the wait ended.
    push rax
    push rcx
    mov rax, SYS_GETPGID
    xor edi, edi
    syscall
    mov rdi, rax
    call tty_set_fg_pgrp
    call post_child_restore
    pop rcx
    pop rax
    test rax, rax
    jle .hfg_gone             ; already reaped: nothing left to wait for
    ; Check if stopped again
    mov eax, [rsp]
    mov ecx, eax
    and ecx, 0xFF
    cmp ecx, 0x7F
    je .hfg_stopped_again
    ; Finished: mark job as done
    mov qword [job_status + rbx*8], 2
    call decode_wait_status
    mov [last_status], rax
    add rsp, 16
    pop r12
    pop rbx
    ret
.hfg_gone:
    mov qword [job_status + rbx*8], 2
    add rsp, 16
    pop r12
    pop rbx
    ret
.hfg_stopped_again:
    mov qword [job_status + rbx*8], 1
    add rsp, 16
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hfg_stopped_msg]
    mov rdx, .hfg_stopped_len
    syscall
    pop r12
    pop rbx
    ret
.hfg_no_job:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.hfg_no_msg]
    mov rdx, .hfg_no_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
    pop r12
    pop rbx
    ret
.hfg_stopped_msg: db 10, "[stopped]", 10
.hfg_stopped_len equ $ - .hfg_stopped_msg
.hfg_no_msg: db "bare: no such job", 10
.hfg_no_len equ $ - .hfg_no_msg

; :bg N - resume a stopped job in background
handle_bg:
    push rbx
    push r12
    mov r12, rdi

    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hbg_last
    call parse_int
    dec rax
    jmp .hbg_resume
.hbg_last:
    mov rax, [job_count]
    dec rax
    test rax, rax
    js .hbg_no_job
.hbg_resume:
    cmp rax, [job_count]
    jae .hbg_no_job
    cmp qword [job_status + rax*8], 2
    je .hbg_no_job
    mov rbx, rax
    ; SIGCONT to the whole group (it went to one process only)
    mov rdi, [job_pgids + rbx*8]
    neg rdi
    mov rax, SYS_KILL
    mov rsi, SIGCONT
    syscall
    ; Mark as running
    mov qword [job_status + rbx*8], 0
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret
.hbg_no_job:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.hbg_no_msg]
    mov rdx, .hbg_no_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
    pop r12
    pop rbx
    ret
.hbg_no_msg: db "bare: no such job", 10
.hbg_no_len equ $ - .hbg_no_msg

; reap_jobs — collect every finished child without blocking, mark its
; job done, then drop done jobs from the end of the table. The main loop
; calls it before each prompt while jobs exist; finished background
; jobs used to stay zombies until :jobs, and the table never shrank.
reap_jobs:
    sub rsp, 16
.rj_wait:
    mov rdi, -1
    lea rsi, [rsp]
    mov edx, WNOHANG
    xor r10d, r10d
    call wait4_retry
    test rax, rax
    jle .rj_trim                   ; none finished, or no children left
    xor ecx, ecx
.rj_find:
    cmp rcx, [job_count]
    jae .rj_wait                   ; a pipe's other commands: no job
    cmp [job_pids + rcx*8], rax
    jne .rj_find_next
    cmp qword [job_status + rcx*8], 2
    jne .rj_mark
.rj_find_next:
    inc rcx
    jmp .rj_find
.rj_mark:
    mov qword [job_status + rcx*8], 2
    jmp .rj_wait
.rj_trim:
    mov rcx, [job_count]
.rj_trim_loop:
    test rcx, rcx
    jz .rj_done
    cmp qword [job_status + rcx*8 - 8], 2
    jne .rj_done
    dec rcx
    jmp .rj_trim_loop
.rj_done:
    mov [job_count], rcx
    add rsp, 16
    ret

; wait4_retry — wait4 with rdi, rsi, rdx, r10 as for the syscall, again
; after EINTR. A window resize (SIGWINCH) used to end the wait early:
; the Ctrl-G editor then read its file back before the edit was done.
wait4_retry:
    mov rax, SYS_WAIT4
    syscall
    cmp rax, -4
    je wait4_retry
    ret

; ══════════════════════════════════════════════════════════════════════
; :theme [name] - list or apply color theme
; ══════════════════════════════════════════════════════════════════════
handle_theme:
    push rbx
    push r12
    push r13
    mov r12, rdi             ; argv array

    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .ht_list
    mov qword [config_dirty], 1

    ; Find theme by name
    lea r13, [theme_names]
    xor ecx, ecx
.ht_search:
    mov rsi, [r13 + rcx*8]
    test rsi, rsi
    jz .ht_not_found
    push rcx
    push rdi
    call strcmp
    pop rdi
    pop rcx
    test rax, rax
    jz .ht_found
    inc rcx
    jmp .ht_search

.ht_found:
    ; Copy theme_data[rcx*16] to color_settings
    imul rax, rcx, NUM_COLORS
    lea rsi, [theme_data + rax]
    lea rdi, [color_settings]
    mov rcx, NUM_COLORS
    rep movsb
    mov qword [last_status], 0
    jmp .ht_done

.ht_not_found:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.ht_err]
    mov rdx, .ht_err_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
    jmp .ht_done

.ht_list:
    ; Print available themes
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.ht_avail]
    mov rdx, .ht_avail_len
    syscall
    lea r13, [theme_names]
    xor ecx, ecx
.ht_list_loop:
    mov rsi, [r13 + rcx*8]
    test rsi, rsi
    jz .ht_list_done
    push rcx
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [r13 + rcx*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.ht_sep]
    mov rdx, 2
    syscall
    pop rcx
    inc rcx
    jmp .ht_list_loop
.ht_list_done:
    call write_nl
    mov qword [last_status], 0

.ht_done:
    pop r13
    pop r12
    pop rbx
    ret

.ht_err: db "bare: unknown theme", 10
.ht_err_len equ $ - .ht_err
.ht_avail: db "Themes: "
.ht_avail_len equ $ - .ht_avail
.ht_sep: db "  "

; ══════════════════════════════════════════════════════════════════════
; :env [VAR | set VAR val | unset VAR] - environment management
; ══════════════════════════════════════════════════════════════════════
handle_env:
    push rbx
    push r12
    mov r12, rdi             ; argv array

    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .henv_list

    ; Check for "set"
    lea rsi, [.henv_set_str]
    call strcmp
    test rax, rax
    jz .henv_set

    ; Check for "unset"
    mov rdi, [r12 + 8]
    lea rsi, [.henv_unset_str]
    call strcmp
    test rax, rax
    jz .henv_unset

    ; Single arg: show specific variable
    mov rdi, [r12 + 8]
    call lookup_env_var
    test rax, rax
    jz .henv_not_found
    mov rsi, rax
    mov rdi, rax
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    syscall
    call write_nl
    jmp .henv_done

.henv_set:
    ; :env set VAR value
    mov rdi, [r12 + 16]     ; VAR
    test rdi, rdi
    jz .henv_done
    mov rsi, [r12 + 24]     ; value
    test rsi, rsi
    jz .henv_done
    ; Build "VAR=value" string in nick_expand_buf
    lea rbx, [nick_expand_buf]
    ; Copy VAR
.henv_set_var:
    mov al, [rdi]
    test al, al
    jz .henv_set_eq
    mov [rbx], al
    inc rdi
    inc rbx
    jmp .henv_set_var
.henv_set_eq:
    mov byte [rbx], '='
    inc rbx
    ; Copy value
.henv_set_val:
    mov al, [rsi]
    test al, al
    jz .henv_set_apply
    mov [rbx], al
    inc rsi
    inc rbx
    jmp .henv_set_val
.henv_set_apply:
    mov byte [rbx], 0
    lea rdi, [nick_expand_buf]
    call env_set_entry
    jmp .henv_done

.henv_unset:
    mov rdi, [r12 + 16]
    test rdi, rdi
    jz .henv_done
    call env_remove_entry
    jmp .henv_done

.henv_not_found:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.henv_nf_msg]
    mov rdx, .henv_nf_len
    syscall
    call log_write_buf
    mov qword [last_status], 1
    jmp .henv_ret

.henv_list:
    ; Print first 30 env vars
    xor ecx, ecx
.henv_list_loop:
    cmp rcx, [env_count]
    jge .henv_done
    cmp rcx, 30
    jge .henv_done
    push rcx
    mov rsi, [env_array + rcx*8]
    test rsi, rsi
    jz .henv_list_next
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [env_array + rcx*8]
    syscall
    call write_nl
.henv_list_next:
    pop rcx
    inc rcx
    jmp .henv_list_loop

.henv_done:
    mov qword [last_status], 0
.henv_ret:
    pop r12
    pop rbx
    ret

.henv_set_str: db "set", 0
.henv_unset_str: db "unset", 0
.henv_nf_msg: db "bare: variable not found", 10
.henv_nf_len equ $ - .henv_nf_msg

; ══════════════════════════════════════════════════════════════════════
; :config [key [value]] - view/change settings
; ══════════════════════════════════════════════════════════════════════
handle_config:
    push rbx
    push r12
    mov r12, rdi

    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hcfg_list

    ; key provided, check for value
    mov rsi, [r12 + 16]
    test rsi, rsi
    jz .hcfg_show_key
    mov qword [config_dirty], 1

    ; Set key = value (delegate to config parser logic)
    ; For now, handle known keys
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_slow]
    call strcmp
    test rax, rax
    jnz .hcfg_check_dedup
    mov rdi, [r12 + 16]
    call parse_int
    mov [slow_cmd_threshold], rax
    jmp .hcfg_done

.hcfg_check_dedup:
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_dedup]
    call strcmp
    test rax, rax
    jnz .hcfg_check_limit
    mov rdi, [r12 + 16]
    cmp byte [rdi], 'f'
    jne .hcfg_ded_smart
    and qword [config_flags], ~(1 << CFG_HIST_DEDUP_SMART)
    or qword [config_flags], (1 << CFG_HIST_DEDUP_FULL)
    jmp .hcfg_done
.hcfg_ded_smart:
    cmp byte [rdi], 's'
    jne .hcfg_ded_off
    and qword [config_flags], ~(1 << CFG_HIST_DEDUP_FULL)
    or qword [config_flags], (1 << CFG_HIST_DEDUP_SMART)
    jmp .hcfg_done
.hcfg_ded_off:
    and qword [config_flags], ~((1 << CFG_HIST_DEDUP_FULL) | (1 << CFG_HIST_DEDUP_SMART))
    jmp .hcfg_done

.hcfg_check_limit:
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_climit]
    call strcmp
    test rax, rax
    jnz .hcfg_check_color
    mov rdi, [r12 + 16]
    call parse_int
    mov [completion_limit], rax
    jmp .hcfg_done

.hcfg_check_color:
    ; Check for c_* color keys
    mov rdi, [r12 + 8]
    cmp word [rdi], 'c_'
    jne .hcfg_check_bool
    lea rdi, [rdi + 2]
    mov rsi, [r12 + 16]
    call config_set_color
    jmp .hcfg_done

.hcfg_check_bool:
    ; Boolean toggles: show_tips, auto_correct, auto_pair, rprompt
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_show_tips]
    call strcmp
    test rax, rax
    jnz .hcfg_cb2
    mov rdi, [r12 + 16]
    mov rsi, CFG_SHOW_TIPS
    call config_set_bool
    jmp .hcfg_done
.hcfg_cb2:
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_auto_correct]
    call strcmp
    test rax, rax
    jnz .hcfg_cb3
    mov rdi, [r12 + 16]
    mov rsi, CFG_AUTO_CORRECT
    call config_set_bool
    jmp .hcfg_done
.hcfg_cb3:
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_auto_pair_str]
    call strcmp
    test rax, rax
    jnz .hcfg_cb4
    mov rdi, [r12 + 16]
    mov rsi, CFG_AUTO_PAIR
    call config_set_bool
    jmp .hcfg_done
.hcfg_cb4:
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_rprompt_str]
    call strcmp
    test rax, rax
    jnz .hcfg_cb5
    mov rdi, [r12 + 16]
    mov rsi, CFG_RPROMPT
    call config_set_bool
    jmp .hcfg_done
.hcfg_cb5:
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_show_git_branch]
    call strcmp
    test rax, rax
    jnz .hcfg_cb6
    mov rdi, [r12 + 16]
    mov rsi, CFG_SHOW_GIT_BRANCH
    call config_set_bool
    jmp .hcfg_done
.hcfg_cb6:
    mov rdi, [r12 + 8]
    lea rsi, [hcfg_git_status_fork]
    call strcmp
    test rax, rax
    jnz .hcfg_done
    mov rdi, [r12 + 16]
    mov rsi, CFG_GIT_STATUS_FORK
    call config_set_bool

.hcfg_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret

.hcfg_show_key:
    ; Show value of a specific key
    jmp .hcfg_done

.hcfg_list:
    ; Print current config
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [hcfg_header]
    mov rdx, hcfg_header_len
    syscall
    ; slow_command_threshold
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [hcfg_slow_label]
    mov rdx, hcfg_slow_label_len
    syscall
    mov rax, [slow_cmd_threshold]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    call write_nl
    ; completion_limit
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [hcfg_climit_label]
    mov rdx, hcfg_climit_label_len
    syscall
    mov rax, [completion_limit]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    call write_nl
    ; Print all colors with preview
    push rbx
    lea rbx, [.hcfg_color_names]
    xor ecx, ecx
.hcfg_color_loop:
    cmp rcx, NUM_COLORS
    jge .hcfg_colors_done
    push rcx
    ; Print "  c_<name> = "
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hcfg_c_prefix]
    mov rdx, 4
    syscall
    mov rcx, [rsp]
    ; Get color name string
    mov rsi, [rbx + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [rbx + rcx*8]
    syscall
    ; " = "
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    ; Print color value
    mov rcx, [rsp]
    movzx eax, byte [color_settings + rcx]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    ; Print color preview: colored block
    mov rcx, [rsp]
    movzx eax, byte [color_settings + rcx]
    lea rdi, [tmp_buf]
    call write_fg_color
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [tmp_buf]
    syscall
    ; Print colored sample text
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hcfg_sample]
    mov rdx, .hcfg_sample_len
    syscall
    ; Reset
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hcfg_reset]
    mov rdx, 4
    syscall
    call write_nl
    pop rcx
    inc rcx
    jmp .hcfg_color_loop
.hcfg_colors_done:
    pop rbx
    jmp .hcfg_done

.hcfg_c_prefix: db "  c_"
.hcfg_sample: db " sample"
.hcfg_sample_len equ $ - .hcfg_sample
.hcfg_reset: db 27, "[0m"
.hcfg_color_names:  ; alias for global color_name_table
color_name_table:
    dq cn_user, cn_host, cn_cwd, cn_prompt
    dq cn_cmd, cn_nick, cn_gnick, cn_path
    dq cn_switch, cn_bookmark, cn_colon, cn_git
    dq cn_stamp, cn_tabsel, cn_tabopt, cn_suggest
    dq cn_user_root, cn_host_root
cn_user: db "user", 0
cn_host: db "host", 0
cn_cwd: db "cwd", 0
cn_prompt: db "prompt", 0
cn_cmd: db "cmd", 0
cn_nick: db "nick", 0
cn_gnick: db "gnick", 0
cn_path: db "path", 0
cn_switch: db "switch", 0
cn_bookmark: db "bookmark", 0
cn_colon: db "colon", 0
cn_git: db "git", 0
cn_stamp: db "stamp", 0
cn_tabsel: db "tabsel", 0
cn_tabopt: db "tabopt", 0
cn_suggest: db "suggest", 0
cn_user_root: db "user_root", 0
cn_host_root: db "host_root", 0

hcfg_header: db "Configuration:", 10
hcfg_header_len equ $ - hcfg_header
hcfg_slow: db "slow_command_threshold", 0
hcfg_slow_label: db "  slow_command_threshold = "
hcfg_slow_label_len equ $ - hcfg_slow_label
hcfg_dedup: db "history_dedup", 0
hcfg_climit: db "completion_limit", 0
hcfg_climit_label: db "  completion_limit = "
hcfg_climit_label_len equ $ - hcfg_climit_label
hcfg_show_tips: db "show_tips", 0
hcfg_auto_correct: db "auto_correct", 0
hcfg_auto_pair_str: db "auto_pair", 0
hcfg_rprompt_str: db "rprompt", 0
hcfg_show_git_branch: db "show_git_branch", 0
hcfg_git_status_fork: db "git_status_fork", 0

; ══════════════════════════════════════════════════════════════════════
; Save config to ~/.barerc
; ══════════════════════════════════════════════════════════════════════
save_config:
    push rbx
    push r12
    push r13

    ; Nothing changed in THIS shell -> no-op. Also skips the two
    ; rename(2) calls that used to dominate idle-exit runtime.
    cmp qword [config_dirty], 0
    je .sc_done_clean

    ; Check if config file on disk is newer than our last save
    ; (another terminal may have saved a newer config)
    sub rsp, 144
    mov rax, SYS_STAT
    lea rdi, [config_path]
    mov rsi, rsp
    syscall
    test rax, rax
    js .sc_no_stat            ; file doesn't exist yet, safe to write
    mov rax, [rsp + 88]       ; file mtime
    cmp rax, [config_save_time]
    jle .sc_no_stat           ; file is older or same, safe to write
    ; File is newer than our last save: another shell (or the user)
    ; wrote it after we loaded. NEVER overwrite -- this held for
    ; loaded shells but a time=0 bypass let never-loaded shells
    ; clobber a real config with compiled defaults (removed 2026-07-07).
    add rsp, 144
    jmp .sc_done
.sc_no_stat:
    add rsp, 144

    ; Atomic save: build config_path_tmp = config_path + ".tmp" and
    ; config_path_bak = config_path + ".bak". Write to .tmp; on
    ; successful close, rename config_path → .bak (preserve last
    ; known-good copy) then .tmp → config_path. If we crash mid-write
    ; the original config_path is untouched; if a future load reads
    ; garbage out of .barerc, the previous version survives in .bak.
    lea rsi, [config_path]
    lea rdi, [config_path_tmp]
.sc_cp_tmp:
    mov al, [rsi]
    mov [rdi], al
    test al, al
    jz .sc_cp_tmp_done
    inc rsi
    inc rdi
    jmp .sc_cp_tmp
.sc_cp_tmp_done:
    ; Per-process tmp (".tmp<pid>"): concurrent exit-saves (a session
    ; zap ends every bare at once) must not share one tmp file — the
    ; first publisher renames it away and corrupts or starves the rest.
    mov dword [rdi], '.tmp'             ; overwrites NUL
    add rdi, 4
    mov rax, [my_pid]
    call itoa                           ; appends decimal pid + NUL
    lea rsi, [config_path]
    lea rdi, [config_path_bak]
.sc_cp_bak:
    mov al, [rsi]
    mov [rdi], al
    test al, al
    jz .sc_cp_bak_done
    inc rsi
    inc rdi
    jmp .sc_cp_bak
.sc_cp_bak_done:
    mov dword [rdi], '.bak'
    mov byte [rdi + 4], 0

    ; Open the .tmp file for writing.
    mov rax, SYS_OPEN
    lea rdi, [config_path_tmp]
    mov rsi, O_WRONLY | O_CREAT | O_TRUNC
    mov rdx, 0o644
    syscall
    test rax, rax
    js .sc_done
    mov r12, rax             ; fd

    ; Write nicks
    xor r13d, r13d
.sc_nick_loop:
    cmp r13, [nick_count]
    jge .sc_gnicks
    ; Write "nick.<name> = <value>\n"
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_nick_pre]
    mov rdx, 5
    syscall
    mov rdi, [nick_names + r13*8]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, [nick_names + r13*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    mov rdi, [nick_values + r13*8]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, [nick_values + r13*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [newline]
    mov rdx, 1
    syscall
    inc r13
    jmp .sc_nick_loop

.sc_gnicks:
    xor r13d, r13d
.sc_gnick_loop:
    cmp r13, [gnick_count]
    jge .sc_abbrevs
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_gnick_pre]
    mov rdx, 6
    syscall
    mov rdi, [gnick_names + r13*8]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, [gnick_names + r13*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    mov rdi, [gnick_values + r13*8]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, [gnick_values + r13*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [newline]
    mov rdx, 1
    syscall
    inc r13
    jmp .sc_gnick_loop

.sc_abbrevs:
    xor r13d, r13d
.sc_abbrev_loop:
    cmp r13, [abbrev_count]
    jge .sc_bookmarks
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_abbrev_pre]
    mov rdx, 7
    syscall
    mov rdi, [abbrev_names + r13*8]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, [abbrev_names + r13*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    mov rdi, [abbrev_values + r13*8]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, [abbrev_values + r13*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [newline]
    mov rdx, 1
    syscall
    inc r13
    jmp .sc_abbrev_loop

.sc_bookmarks:
    xor r13d, r13d
.sc_bm_loop:
    cmp r13, [bm_count]
    jge .sc_colors
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_bm_pre]
    mov rdx, 3
    syscall
    mov rdi, [bm_names + r13*8]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, [bm_names + r13*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    mov rdi, [bm_paths + r13*8]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov rsi, [bm_paths + r13*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [newline]
    mov rdx, 1
    syscall
    inc r13
    jmp .sc_bm_loop

.sc_colors:
    ; Write color settings
    xor r13d, r13d
    lea rbx, [color_name_table]
.sc_color_loop:
    cmp r13, NUM_COLORS
    jge .sc_dir_colors
    ; "c_<name> = <value>\n"
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_c_pre]
    mov rdx, 2
    syscall
    ; Write color name
    push r13
    mov rsi, [rbx + r13*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    mov r13, [rsp]
    mov rsi, [rbx + r13*8]
    syscall
    ; " = "
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    ; Write value
    mov r13, [rsp]
    movzx eax, byte [color_settings + r13]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [newline]
    mov rdx, 1
    syscall
    pop r13
    inc r13
    jmp .sc_color_loop

.sc_c_pre: db "c_"

.sc_dir_colors:
    ; Write dir_color entries (round-trip the user's pattern table so
    ; manual additions to ~/.barerc survive auto-save). Format:
    ;   dir_color = <pattern> <code>\n
    xor r13d, r13d
.sc_dc_loop:
    cmp r13, [dir_color_count]
    jge .sc_dc_done
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_dir_color_pre]
    mov rdx, .sc_dir_color_pre_len
    syscall
    ; Pattern
    mov rsi, [dir_color_pat_ptrs + r13*8]
    mov rdx, [dir_color_pat_lens + r13*8]
    mov rax, SYS_WRITE
    mov rdi, r12
    syscall
    ; Space
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_dc_space]
    mov rdx, 1
    syscall
    ; Code (decimal)
    movzx eax, byte [dir_color_codes + r13]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [num_buf]
    syscall
    ; Newline
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [newline]
    mov rdx, 1
    syscall
    inc r13
    jmp .sc_dc_loop
.sc_dc_done:

.sc_settings:
    ; Write boolean/numeric settings
    ; show_tips
    mov rax, SYS_WRITE
    mov rdi, r12
    test qword [config_flags], (1 << CFG_SHOW_TIPS)
    jz .sc_tips_false
    lea rsi, [.sc_show_tips_true]
    mov rdx, .sc_show_tips_true_len
    jmp .sc_tips_write
.sc_tips_false:
    lea rsi, [.sc_show_tips_false]
    mov rdx, .sc_show_tips_false_len
.sc_tips_write:
    syscall
    ; auto_correct
    mov rax, SYS_WRITE
    mov rdi, r12
    test qword [config_flags], (1 << CFG_AUTO_CORRECT)
    jz .sc_ac_false
    lea rsi, [.sc_auto_correct_true]
    mov rdx, .sc_auto_correct_true_len
    jmp .sc_ac_write
.sc_ac_false:
    lea rsi, [.sc_auto_correct_false]
    mov rdx, .sc_auto_correct_false_len
.sc_ac_write:
    syscall
    ; auto_pair
    mov rax, SYS_WRITE
    mov rdi, r12
    test qword [config_flags], (1 << CFG_AUTO_PAIR)
    jz .sc_ap_false
    lea rsi, [.sc_auto_pair_true]
    mov rdx, .sc_auto_pair_true_len
    jmp .sc_ap_write
.sc_ap_false:
    lea rsi, [.sc_auto_pair_false]
    mov rdx, .sc_auto_pair_false_len
.sc_ap_write:
    syscall
    ; rprompt
    mov rax, SYS_WRITE
    mov rdi, r12
    test qword [config_flags], (1 << CFG_RPROMPT)
    jz .sc_rp_false
    lea rsi, [.sc_rprompt_true]
    mov rdx, .sc_rprompt_true_len
    jmp .sc_rp_write
.sc_rp_false:
    lea rsi, [.sc_rprompt_false]
    mov rdx, .sc_rprompt_false_len
.sc_rp_write:
    syscall
    ; show_git_branch
    mov rax, SYS_WRITE
    mov rdi, r12
    test qword [config_flags], (1 << CFG_SHOW_GIT_BRANCH)
    jz .sc_gb_false
    lea rsi, [.sc_git_branch_true]
    mov rdx, .sc_git_branch_true_len
    jmp .sc_gb_write
.sc_gb_false:
    lea rsi, [.sc_git_branch_false]
    mov rdx, .sc_git_branch_false_len
.sc_gb_write:
    syscall
    ; git_status_fork
    mov rax, SYS_WRITE
    mov rdi, r12
    test qword [config_flags], (1 << CFG_GIT_STATUS_FORK)
    jz .sc_gsf_false
    lea rsi, [.sc_gsf_true_str]
    mov rdx, .sc_gsf_true_str_len
    jmp .sc_gsf_write
.sc_gsf_false:
    lea rsi, [.sc_gsf_false_str]
    mov rdx, .sc_gsf_false_str_len
.sc_gsf_write:
    syscall
    ; completion_fuzzy
    mov rax, SYS_WRITE
    mov rdi, r12
    test qword [config_flags], (1 << CFG_COMPLETION_FUZZY)
    jz .sc_cf_false
    lea rsi, [.sc_comp_fuzzy_true]
    mov rdx, .sc_comp_fuzzy_true_len
    jmp .sc_cf_write
.sc_cf_false:
    lea rsi, [.sc_comp_fuzzy_false]
    mov rdx, .sc_comp_fuzzy_false_len
.sc_cf_write:
    syscall
    ; history_dedup
    mov rax, SYS_WRITE
    mov rdi, r12
    test qword [config_flags], (1 << CFG_HIST_DEDUP_FULL)
    jnz .sc_hd_full
    test qword [config_flags], (1 << CFG_HIST_DEDUP_SMART)
    jnz .sc_hd_smart
    lea rsi, [.sc_hd_off]
    mov rdx, .sc_hd_off_len
    jmp .sc_hd_write
.sc_hd_full:
    lea rsi, [.sc_hd_full_str]
    mov rdx, .sc_hd_full_len
    jmp .sc_hd_write
.sc_hd_smart:
    lea rsi, [.sc_hd_smart_str]
    mov rdx, .sc_hd_smart_len
.sc_hd_write:
    syscall
    ; slow_command_threshold
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_slow_pre]
    mov rdx, .sc_slow_pre_len
    syscall
    mov rax, [slow_cmd_threshold]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [newline]
    mov rdx, 1
    syscall
    ; completion_limit
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [.sc_climit_pre]
    mov rdx, .sc_climit_pre_len
    syscall
    mov rax, [completion_limit]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, r12
    lea rsi, [newline]
    mov rdx, 1
    syscall

.sc_close:
    mov rax, SYS_CLOSE
    mov rdi, r12
    syscall
    ; No-gap publish: snapshot the current config to .bak via link(2)
    ; (same bytes under a second name; the config file itself never
    ; moves), then rename the tmp over config_path in ONE atomic step.
    ; The old rename(rc→bak) + rename(tmp→rc) pair left a window with
    ; no .barerc at all; a session zap killing several exiting bares
    ; inside that window nuked the config (2026-07-14, second nuke).
    mov rax, SYS_UNLINK
    lea rdi, [config_path_bak]
    syscall                              ; ignore: first save has no .bak
    mov rax, SYS_LINK
    lea rdi, [config_path]
    lea rsi, [config_path_bak]
    syscall                              ; ignore: first save has no rc
    mov rax, SYS_RENAME
    lea rdi, [config_path_tmp]
    lea rsi, [config_path]
    syscall
    ; Record save time
    sub rsp, 16
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    mov rsi, rsp
    syscall
    mov rax, [rsp]
    add rsp, 16
    ; Stat the file to get its mtime (filesystem time, not monotonic)
    sub rsp, 144
    mov rax, SYS_STAT
    lea rdi, [config_path]
    mov rsi, rsp
    syscall
    mov rax, [rsp + 88]
    mov [config_save_time], rax
    add rsp, 144

.sc_done_clean:
.sc_done:
    pop r13
    pop r12
    pop rbx
    ret

.sc_nick_pre: db "nick."
.sc_gnick_pre: db "gnick."
.sc_abbrev_pre: db "abbrev."
.sc_bm_pre: db "bm."
.sc_dir_color_pre: db "dir_color = "
.sc_dir_color_pre_len equ $ - .sc_dir_color_pre
.sc_dc_space: db " "
.sc_show_tips_true: db "show_tips = true", 10
.sc_show_tips_true_len equ $ - .sc_show_tips_true
.sc_show_tips_false: db "show_tips = false", 10
.sc_show_tips_false_len equ $ - .sc_show_tips_false
.sc_auto_correct_true: db "auto_correct = true", 10
.sc_auto_correct_true_len equ $ - .sc_auto_correct_true
.sc_auto_correct_false: db "auto_correct = false", 10
.sc_auto_correct_false_len equ $ - .sc_auto_correct_false
.sc_auto_pair_true: db "auto_pair = true", 10
.sc_auto_pair_true_len equ $ - .sc_auto_pair_true
.sc_auto_pair_false: db "auto_pair = false", 10
.sc_auto_pair_false_len equ $ - .sc_auto_pair_false
.sc_rprompt_true: db "rprompt = true", 10
.sc_rprompt_true_len equ $ - .sc_rprompt_true
.sc_rprompt_false: db "rprompt = false", 10
.sc_rprompt_false_len equ $ - .sc_rprompt_false
.sc_git_branch_true: db "show_git_branch = true", 10
.sc_git_branch_true_len equ $ - .sc_git_branch_true
.sc_git_branch_false: db "show_git_branch = false", 10
.sc_git_branch_false_len equ $ - .sc_git_branch_false
.sc_gsf_true_str: db "git_status_fork = true", 10
.sc_gsf_true_str_len equ $ - .sc_gsf_true_str
.sc_gsf_false_str: db "git_status_fork = false", 10
.sc_gsf_false_str_len equ $ - .sc_gsf_false_str
.sc_comp_fuzzy_true: db "completion_fuzzy = true", 10
.sc_comp_fuzzy_true_len equ $ - .sc_comp_fuzzy_true
.sc_comp_fuzzy_false: db "completion_fuzzy = false", 10
.sc_comp_fuzzy_false_len equ $ - .sc_comp_fuzzy_false
.sc_hd_off: db "history_dedup = off", 10
.sc_hd_off_len equ $ - .sc_hd_off
.sc_hd_full_str: db "history_dedup = full", 10
.sc_hd_full_len equ $ - .sc_hd_full_str
.sc_hd_smart_str: db "history_dedup = smart", 10
.sc_hd_smart_len equ $ - .sc_hd_smart_str
.sc_slow_pre: db "slow_command_threshold = "
.sc_slow_pre_len equ $ - .sc_slow_pre
.sc_climit_pre: db "completion_limit = "
.sc_climit_pre_len equ $ - .sc_climit_pre

; ══════════════════════════════════════════════════════════════════════
; Save undo state (snapshot of line_buf)
; Stores up to 4 snapshots in a circular buffer
; ══════════════════════════════════════════════════════════════════════
save_undo_state:
    push rbx
    push r12
    mov rax, [undo_count]
    cmp rax, 4
    jl .sus_ok
    ; Shift snapshots down (drop oldest)
    lea rdi, [undo_stack]
    lea rsi, [undo_stack + 4096]
    mov rcx, 4096 * 3
    rep movsb
    ; Shift positions
    mov rax, [undo_positions + 8]
    mov [undo_positions], rax
    mov rax, [undo_positions + 16]
    mov [undo_positions + 8], rax
    mov rax, [undo_positions + 24]
    mov [undo_positions + 16], rax
    mov qword [undo_count], 3
    mov rax, 3
.sus_ok:
    ; Copy line_buf to undo_stack[undo_count]
    imul rcx, rax, 4096
    lea rdi, [undo_stack + rcx]
    lea rsi, [line_buf]
    xor ecx, ecx
.sus_copy:
    mov bl, [rsi + rcx]
    mov [rdi + rcx], bl
    test bl, bl
    jz .sus_done
    inc rcx
    cmp rcx, 4095
    jge .sus_done
    jmp .sus_copy
.sus_done:
    mov byte [rdi + rcx], 0
    mov [undo_positions + rax*8], r12
    inc qword [undo_count]
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Check if line needs continuation (multi-line editing)
; Returns: rax = 1 if continuation needed, 0 if not
; Checks for: trailing \, trailing |, trailing &&, trailing ||,
; unclosed single/double quotes
; ══════════════════════════════════════════════════════════════════════
check_continuation:
    mov rcx, [line_len]
    test rcx, rcx
    jz .cc_no

    ; Check for trailing backslash
    dec rcx
    cmp byte [line_buf + rcx], '\'
    je .cc_yes

    ; Skip trailing spaces
.cc_skip_trail:
    test rcx, rcx
    jz .cc_check_quotes
    cmp byte [line_buf + rcx], ' '
    jne .cc_check_trail
    dec rcx
    jmp .cc_skip_trail

.cc_check_trail:
    ; Check for trailing |
    cmp byte [line_buf + rcx], '|'
    je .cc_yes
    ; Check for trailing && (need at least 2 chars)
    test rcx, rcx
    jz .cc_check_quotes
    cmp byte [line_buf + rcx], '&'
    jne .cc_check_quotes
    cmp byte [line_buf + rcx - 1], '&'
    je .cc_yes

.cc_check_quotes:
    ; Count unmatched quotes
    xor ecx, ecx             ; position
    xor edx, edx             ; single quote count
    xor r8d, r8d             ; double quote count
.cc_quote_loop:
    cmp rcx, [line_len]
    jge .cc_quote_done
    cmp byte [line_buf + rcx], 0x27
    jne .cc_not_sq
    inc edx
    jmp .cc_quote_next
.cc_not_sq:
    cmp byte [line_buf + rcx], '"'
    jne .cc_quote_next
    inc r8d
.cc_quote_next:
    inc rcx
    jmp .cc_quote_loop
.cc_quote_done:
    ; Odd number of either quote type means unclosed
    test edx, 1
    jnz .cc_yes
    test r8d, 1
    jnz .cc_yes

.cc_no:
    xor eax, eax
    ret
.cc_yes:
    mov eax, 1
    ret

; ══════════════════════════════════════════════════════════════════════
; Syntax highlighting: write line_buf with colors to stdout
; Colors the first word as command (check nick/builtin), switches as
; cyan, paths as yellow, and the rest as default command color.
; ══════════════════════════════════════════════════════════════════════
; Syntax highlighting: process line_buf char by char
; Colors: commands, colon commands, nicks, switches (-x), pipe chars
; Handles pipe segments (each | starts a new command context)
syntax_highlight_line:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r13, [line_len]
    test r13, r13
    jz .shl_done

    lea rdi, [suggestion_buf]
    xor ebx, ebx             ; output position
    xor ecx, ecx             ; input position
    mov r15, 1               ; r15 = 1 means "next word is a command"

.shl_char:
    cmp rcx, r13
    jge .shl_write_output
    movzx eax, byte [line_buf + rcx]

    ; Pipe: reset command flag for next segment
    cmp al, '|'
    jne .shl_not_pipe
    ; Check for || (not a pipe, it's OR)
    cmp rcx, r13
    jge .shl_copy_pipe
    cmp byte [line_buf + rcx + 1], '|'
    je .shl_copy_pipe
    ; Single pipe: copy it, set command flag
    mov [rdi + rbx], al
    inc rbx
    inc rcx
    ; Skip spaces after pipe
.shl_pipe_skip:
    cmp rcx, r13
    jge .shl_write_output
    cmp byte [line_buf + rcx], ' '
    jne .shl_pipe_cmd
    mov byte [rdi + rbx], ' '
    inc rbx
    inc rcx
    jmp .shl_pipe_skip
.shl_pipe_cmd:
    mov r15, 1               ; next word is command
    jmp .shl_char
.shl_copy_pipe:
    mov [rdi + rbx], al
    inc rbx
    inc rcx
    jmp .shl_char

.shl_not_pipe:
    ; Semicolon: also starts new command
    cmp al, ';'
    jne .shl_not_semi
    mov [rdi + rbx], al
    inc rbx
    inc rcx
    mov r15, 1
    jmp .shl_char
.shl_not_semi:

    ; Space: just copy
    cmp al, ' '
    jne .shl_not_space
    mov [rdi + rbx], al
    inc rbx
    inc rcx
    jmp .shl_char
.shl_not_space:

    ; If this is a command position (r15=1), color the word
    test r15, r15
    jz .shl_not_cmd

    ; Determine command color
    mov r14, rcx             ; save word start
    ; Find word end
.shl_cmd_end:
    cmp rcx, r13
    jge .shl_cmd_color
    cmp byte [line_buf + rcx], ' '
    je .shl_cmd_color
    cmp byte [line_buf + rcx], '|'
    je .shl_cmd_color
    cmp byte [line_buf + rcx], ';'
    je .shl_cmd_color
    inc rcx
    jmp .shl_cmd_end
.shl_cmd_color:
    ; rcx = word end, r14 = word start
    push rcx
    ; Determine command color by type
    ; First, copy the word to num_buf for null-terminated lookup
    push rcx
    mov rdx, r14
    lea rdi, [num_buf]
.shl_cmd_extract:
    cmp rdx, [rsp]
    jge .shl_cmd_null
    movzx eax, byte [line_buf + rdx]
    mov [rdi], al
    inc rdi
    inc rdx
    jmp .shl_cmd_extract
.shl_cmd_null:
    mov byte [rdi], 0
    pop rcx

    ; Check type: colon command, nick, builtin, executable, or unknown
    cmp byte [line_buf + r14], ':'
    je .shl_cmd_is_colon

    ; Check if it's a nick
    push rcx
    lea rdi, [num_buf]
    call is_nick_name
    pop rcx
    test rax, rax
    jnz .shl_cmd_is_nick

    ; Check if it's a builtin (cd, exit, pwd, export, unset, history, time, pushd, popd)
    push rcx
    lea rdi, [num_buf]
    call .shl_is_builtin
    pop rcx
    test rax, rax
    jnz .shl_cmd_is_exe

    ; Check if it's in exe cache
    push rcx
    lea rdi, [num_buf]
    call is_exe_cached
    pop rcx
    test rax, rax
    jnz .shl_cmd_is_exe

    ; If path contains '/', check if file is executable via stat
    lea rsi, [num_buf]
.shl_check_path_slash:
    movzx eax, byte [rsi]
    test al, al
    jz .shl_cmd_no_color         ; no slash, unknown command
    cmp al, '/'
    je .shl_check_stat
    inc rsi
    jmp .shl_check_path_slash
.shl_check_stat:
    ; stat the file to check if it exists and is executable
    push rcx
    sub rsp, 144                 ; struct stat
    mov rax, SYS_STAT
    lea rdi, [num_buf]
    mov rsi, rsp
    syscall
    test rax, rax
    js .shl_stat_fail
    ; Check it's a regular file (not directory) and executable
    mov eax, [rsp + 24]         ; st_mode
    mov ecx, eax
    and ecx, 0xF000             ; S_IFMT mask
    cmp ecx, 0x8000             ; S_IFREG (regular file)
    jne .shl_stat_fail
    test eax, 0o100             ; S_IXUSR
    jz .shl_stat_fail
    add rsp, 144
    pop rcx
    jmp .shl_cmd_is_exe
.shl_stat_fail:
    add rsp, 144
    pop rcx

    ; Unknown command: copy without color
    jmp .shl_cmd_no_color

.shl_cmd_is_colon:
    movzx eax, byte [color_settings + C_COLON]
    jmp .shl_cmd_apply_color
.shl_cmd_is_nick:
    movzx eax, byte [color_settings + C_NICK]
    jmp .shl_cmd_apply_color
.shl_cmd_is_exe:
    movzx eax, byte [color_settings + C_CMD]

.shl_cmd_apply_color:
    push rax
    lea rdi, [suggestion_buf + rbx]
    call write_fg_color
    add rbx, rax
    pop rax
    lea rdi, [suggestion_buf]
    mov rcx, [rsp]
    mov rdx, r14
.shl_cmd_copy:
    cmp rdx, rcx
    jge .shl_cmd_reset
    movzx eax, byte [line_buf + rdx]
    mov [rdi + rbx], al
    inc rbx
    inc rdx
    jmp .shl_cmd_copy
.shl_cmd_reset:
    mov byte [rdi + rbx], 27
    mov byte [rdi + rbx + 1], '['
    mov byte [rdi + rbx + 2], '0'
    mov byte [rdi + rbx + 3], 'm'
    add rbx, 4
    pop rcx
    mov r15, 0
    jmp .shl_char

.shl_cmd_no_color:
    lea rdi, [suggestion_buf]
    mov rcx, [rsp]
    mov rdx, r14
.shl_plain_copy:
    cmp rdx, rcx
    jge .shl_plain_done
    movzx eax, byte [line_buf + rdx]
    mov [rdi + rbx], al
    inc rbx
    inc rdx
    jmp .shl_plain_copy
.shl_plain_done:
    pop rcx
    mov r15, 0
    jmp .shl_char

; Check if num_buf is a builtin command. rdi = word. Returns rax=1/0.
.shl_is_builtin:
    push rsi
    lea rsi, [str_cd]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    lea rsi, [str_exit]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    lea rsi, [str_pwd]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    lea rsi, [str_export]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    lea rsi, [str_unset]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    lea rsi, [str_history]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    lea rsi, [str_time]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    lea rsi, [str_pushd]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    lea rsi, [str_popd]
    call strcmp
    test rax, rax
    jz .shl_bi_yes
    pop rsi
    xor eax, eax
    ret
.shl_bi_yes:
    pop rsi
    mov eax, 1
    ret

.shl_not_cmd:
    ; Switch coloring (-x or --x)
    cmp al, '-'
    jne .shl_not_switch
    test rcx, rcx
    jz .shl_not_switch
    cmp byte [line_buf + rcx - 1], ' '
    jne .shl_not_switch
    ; Color switch
    push rcx
    movzx eax, byte [color_settings + C_SWITCH]
    lea rdi, [suggestion_buf + rbx]
    call write_fg_color
    add rbx, rax
    pop rcx
    lea rdi, [suggestion_buf]
.shl_sw_ch:
    cmp rcx, r13
    jge .shl_sw_reset
    movzx eax, byte [line_buf + rcx]
    cmp al, ' '
    je .shl_sw_reset
    mov [rdi + rbx], al
    inc rbx
    inc rcx
    jmp .shl_sw_ch
.shl_sw_reset:
    mov byte [rdi + rbx], 27
    mov byte [rdi + rbx + 1], '['
    mov byte [rdi + rbx + 2], '0'
    mov byte [rdi + rbx + 3], 'm'
    add rbx, 4
    jmp .shl_char

.shl_not_switch:
    ; Default: copy character as-is. (Path-pattern coloring is handled
    ; in the PROMPT cwd render, not here on arg tokens — that's where
    ; the user wanted it per the rush UX.)
    lea rdi, [suggestion_buf]
    mov [rdi + rbx], al
    inc rbx
    inc rcx
    jmp .shl_char

.shl_write_output:
    lea rdi, [suggestion_buf]
    ; Final reset
    mov byte [rdi + rbx], 27
    mov byte [rdi + rbx + 1], '['
    mov byte [rdi + rbx + 2], '0'
    mov byte [rdi + rbx + 3], 'm'
    add rbx, 4
    ; Save output length for batched callers
    mov [shl_output_len], rbx
    ; Write (unless caller will batch)
    cmp qword [render_to_buf], 0
    jnz .shl_done
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [suggestion_buf]
    mov rdx, rbx
    syscall

.shl_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Tab complete $VAR from environment
; ══════════════════════════════════════════════════════════════════════
; Tab complete switches by running "command --help" and parsing output
; Reads first word from line_buf as the command name.
; Matches switches starting with tab_word_buf prefix.
; ══════════════════════════════════════════════════════════════════════
tab_complete_switch:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov qword [tab_count], 0
    mov qword [tab_buf_pos], 0

    ; Extract command name (first word of line_buf)
    lea rsi, [line_buf]
    lea rdi, [switch_cmd_buf]
    xor ecx, ecx
.tcs_copy_cmd:
    movzx eax, byte [rsi + rcx]
    test al, al
    jz .tcs_cmd_done
    cmp al, ' '
    je .tcs_cmd_done
    mov [rdi + rcx], al
    inc rcx
    cmp rcx, 250
    jge .tcs_cmd_done
    jmp .tcs_copy_cmd
.tcs_cmd_done:
    mov byte [rdi + rcx], 0
    test rcx, rcx
    jz .tcs_done

    ; Get prefix length
    lea rdi, [tab_word_buf]
    call strlen
    mov r13, rax             ; prefix length

    ; Create pipe
    mov rax, SYS_PIPE
    lea rdi, [pipe_fds]
    syscall
    test rax, rax
    jnz .tcs_done

    ; Fork
    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .tcs_child
    js .tcs_close_pipe

    ; Parent: close write end, read output
    mov r15, rax             ; child pid
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall

    ; Read help output into switch_help_buf
    xor r12d, r12d             ; total bytes read
.tcs_read_loop:
    mov rax, SYS_READ
    mov edi, [pipe_fds]
    lea rsi, [switch_help_buf + r12]
    mov rdx, 4096
    mov rcx, 16384
    sub rcx, r12
    cmp rdx, rcx
    jle .tcs_read_ok
    mov rdx, rcx
    test rdx, rdx
    jle .tcs_read_done
.tcs_read_ok:
    syscall
    cmp rax, -4               ; EINTR: keep reading, a short help text
    je .tcs_read_loop         ; loses the switch list
    test rax, rax
    jle .tcs_read_done
    add r12, rax
    jmp .tcs_read_loop
.tcs_read_done:
    mov byte [switch_help_buf + r12], 0

    ; Close read end
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall

    ; Wait for child
    sub rsp, 16
    mov rdi, r15
    lea rsi, [rsp]
    xor edx, edx
    xor r10d, r10d
    call wait4_retry
    add rsp, 16

    ; Parse help output for switches
    lea rsi, [switch_help_buf]
    mov r14, r12             ; total bytes
.tcs_parse:
    ; Find next '-' that follows whitespace or start-of-line
    cmp rsi, switch_help_buf
    jl .tcs_done
    lea rax, [switch_help_buf + r14]
    cmp rsi, rax
    jge .tcs_done
.tcs_scan_dash:
    lea rax, [switch_help_buf + r14]
    cmp rsi, rax
    jge .tcs_done
    cmp byte [rsi], '-'
    jne .tcs_scan_next
    ; Check previous char is whitespace or start
    cmp rsi, switch_help_buf
    je .tcs_found_switch
    movzx eax, byte [rsi - 1]
    cmp al, ' '
    je .tcs_found_switch
    cmp al, 9
    je .tcs_found_switch
    cmp al, 10
    je .tcs_found_switch
    cmp al, ','
    je .tcs_found_switch
    cmp al, '['
    je .tcs_found_switch
    cmp al, '('
    je .tcs_found_switch
.tcs_scan_next:
    inc rsi
    jmp .tcs_scan_dash

.tcs_found_switch:
    ; Validate: char after initial dash(es) must be a letter
    ; Skip leading dashes
    push rsi
    mov rdi, rsi
    xor ecx, ecx
    cmp byte [rdi], '-'
    jne .tcs_sw_invalid
    inc ecx
    cmp byte [rdi + 1], '-'
    jne .tcs_sw_check_alpha
    inc ecx
.tcs_sw_check_alpha:
    movzx eax, byte [rdi + rcx]
    ; Must be a letter after the dashes
    cmp al, 'a'
    jb .tcs_sw_check_upper
    cmp al, 'z'
    jbe .tcs_sw_valid
.tcs_sw_check_upper:
    cmp al, 'A'
    jb .tcs_sw_invalid
    cmp al, 'Z'
    jbe .tcs_sw_valid
.tcs_sw_invalid:
    pop rsi
    inc rsi
    jmp .tcs_parse
.tcs_sw_valid:
    pop rsi
    ; Extract switch word (until space, comma, =, ], ), <, newline, or null)
    push rsi                 ; save start
    mov rdi, rsi
    xor ecx, ecx
.tcs_sw_len:
    movzx eax, byte [rdi + rcx]
    test al, al
    jz .tcs_sw_end
    cmp al, ' '
    je .tcs_sw_end
    cmp al, ','
    je .tcs_sw_end
    cmp al, '='
    je .tcs_sw_end
    cmp al, '['
    je .tcs_sw_end
    cmp al, ']'
    je .tcs_sw_end
    cmp al, '('
    je .tcs_sw_end
    cmp al, ')'
    je .tcs_sw_end
    cmp al, '<'
    je .tcs_sw_end
    cmp al, 10
    je .tcs_sw_end
    cmp al, 9
    je .tcs_sw_end
    inc rcx
    cmp rcx, 60
    jge .tcs_sw_end
    jmp .tcs_sw_len
.tcs_sw_end:
    ; rcx = switch length, rdi = switch start
    pop rsi                  ; restore scan position
    test rcx, rcx
    jz .tcs_sw_skip
    cmp rcx, 1
    jle .tcs_sw_skip         ; just "-" alone, skip

    ; Check if it matches our prefix
    push rcx
    push rsi
    xor ebx, ebx
.tcs_prefix_cmp:
    cmp rbx, r13
    jge .tcs_prefix_match
    cmp rbx, rcx
    jge .tcs_prefix_no
    movzx eax, byte [tab_word_buf + rbx]
    cmp al, [rdi + rbx]
    jne .tcs_prefix_no
    inc rbx
    jmp .tcs_prefix_cmp

.tcs_prefix_match:
    ; Check for duplicates
    push rdi
    push rcx
    ; Null-terminate switch in a temp buffer
    lea rdi, [switch_tmp_buf]
    pop r12                  ; rcx = length
    push r12
    mov rsi, [rsp + 16]      ; original rdi (switch start, from stack)
    ; Actually, let me simplify: copy to temp, null-terminate
    xor ebx, ebx
.tcs_cp_sw:
    cmp rbx, r12
    jge .tcs_cp_sw_done
    movzx eax, byte [rsi + rbx]
    mov [rdi + rbx], al
    inc rbx
    jmp .tcs_cp_sw
.tcs_cp_sw_done:
    mov byte [rdi + rbx], 0
    ; Check dedup
    lea rdi, [switch_tmp_buf]
    xor ebx, ebx
.tcs_dedup_loop:
    cmp rbx, [tab_count]
    jge .tcs_dedup_ok
    push rbx
    push rdi
    mov rsi, [tab_results + rbx*8]
    call strcmp
    pop rdi
    pop rbx
    test rax, rax
    jz .tcs_dedup_skip
    inc rbx
    jmp .tcs_dedup_loop

.tcs_dedup_ok:
    ; Add to results
    cmp qword [tab_count], MAX_TAB_RESULTS - 1
    jge .tcs_dedup_skip
    mov rcx, [tab_buf_pos]
    lea rbx, [tab_buf + rcx]
    lea rsi, [switch_tmp_buf]
    mov rdi, rbx
.tcs_store_copy:
    mov al, [rsi]
    mov [rdi], al
    test al, al
    jz .tcs_store_done
    inc rsi
    inc rdi
    jmp .tcs_store_copy
.tcs_store_done:
    mov byte [rdi], 0
    ; Calculate new buf_pos
    lea rdi, [switch_tmp_buf]
    call strlen
    inc rax
    add rax, [tab_buf_pos]
    mov [tab_buf_pos], rax
    mov rax, [tab_count]
    mov [tab_results + rax*8], rbx
    mov byte [tab_types + rax], 0    ; no d_type for switches
    inc qword [tab_count]

.tcs_dedup_skip:
    pop rcx
    pop rdi
    pop rsi
    pop rcx
    jmp .tcs_sw_advance

.tcs_prefix_no:
    pop rsi
    pop rcx

.tcs_sw_skip:
.tcs_sw_advance:
    add rsi, rcx
    test rcx, rcx
    jz .tcs_sw_inc1
    jmp .tcs_parse
.tcs_sw_inc1:
    inc rsi
    jmp .tcs_parse

.tcs_close_pipe:
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall
.tcs_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.tcs_child:
    ; Child: redirect stdout and stderr to write end of pipe
    ; Close stdin so commands without --help exit immediately
    mov rax, SYS_OPEN
    lea rdi, [.tcs_devnull]
    xor esi, esi             ; O_RDONLY
    xor edx, edx
    syscall
    test rax, rax
    js .tcs_child_skip_stdin
    mov rbx, rax             ; save /dev/null fd
    mov rax, SYS_DUP2
    mov edi, ebx
    xor esi, esi             ; stdin = 0
    syscall
    mov rax, SYS_CLOSE
    mov edi, ebx             ; close original /dev/null fd
    syscall
.tcs_child_skip_stdin:
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]      ; close read end
    syscall
    ; dup2(write_fd, 1)
    mov rax, SYS_DUP2
    mov edi, [pipe_fds + 4]
    mov esi, 1
    syscall
    ; dup2(write_fd, 2) - merge stderr
    mov rax, SYS_DUP2
    mov edi, [pipe_fds + 4]
    mov esi, 2
    syscall
    ; close original write fd
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall
    ; exec command with --help
    ; Build argv: [cmd_path, "--help", NULL]
    lea rdi, [switch_cmd_buf]
    call find_in_path
    test rax, rax
    jz .tcs_child_exit
    ; Path is in exec_path buffer
    ; argv on stack
    sub rsp, 32
    lea rax, [exec_path]
    mov [rsp], rax           ; argv[0] = full path
    lea rax, [.tcs_help_str]
    mov [rsp + 8], rax       ; argv[1] = "--help"
    mov qword [rsp + 16], 0  ; argv[2] = NULL
    ; execve
    mov rdi, [rsp]           ; path
    mov rsi, rsp             ; argv
    mov rdx, [envp]          ; envp
    mov rax, SYS_EXECVE
    syscall
.tcs_child_exit:
    mov rdi, 1
    mov rax, SYS_EXIT
    syscall
.tcs_help_str: db "--help", 0
.tcs_devnull: db "/dev/null", 0

; rdi = word starting with $
; ══════════════════════════════════════════════════════════════════════
; Tab complete $VAR: search env_array for vars matching prefix
; rdi = tab_word_buf containing "$PREFIX"
tab_complete_var:
    push rbx
    push r12
    push r13
    push r14

    ; Extract prefix after $
    mov r12, rdi             ; r12 = tab_word_buf ("$HO")
    lea r13, [rdi + 1]       ; r13 = prefix ("HO")
    mov rdi, r13
    call strlen
    mov r14, rax             ; r14 = prefix length (2 for "HO")

    mov qword [tab_count], 0
    mov qword [tab_buf_pos], 0

    xor r12d, r12d             ; loop counter
.tcv_loop:
    cmp r12, [env_count]
    jge .tcv_done
    mov rsi, [env_array + r12*8]
    test rsi, rsi
    jz .tcv_next

    ; Compare prefix against env var name
    xor ecx, ecx
.tcv_cmp:
    cmp rcx, r14
    jge .tcv_prefix_match    ; all prefix chars matched
    movzx eax, byte [r13 + rcx]  ; prefix char
    movzx edx, byte [rsi + rcx]  ; env var char
    cmp dl, '='              ; hit = before prefix ended = no match
    je .tcv_next
    test dl, dl              ; hit null before prefix ended = no match
    jz .tcv_next
    cmp al, dl
    jne .tcv_next
    inc rcx
    jmp .tcv_cmp

.tcv_prefix_match:
    ; env var at rsi starts with our prefix
    ; Extract var name (up to '=') and store as "$VARNAME"
    cmp qword [tab_count], MAX_TAB_RESULTS - 1
    jge .tcv_next

    ; Write "$" + varname to tab_buf at current position
    mov rax, [tab_buf_pos]
    lea rdi, [tab_buf + rax]
    ; Store pointer in tab_results
    mov rbx, [tab_count]
    mov [tab_results + rbx*8], rdi

    ; Write $
    mov byte [rdi], 0x24     ; '$'
    inc rdi

    ; Copy var name from env entry until '='
    xor ecx, ecx
.tcv_copy:
    movzx eax, byte [rsi + rcx]
    test al, al
    jz .tcv_copied
    cmp al, '='
    je .tcv_copied
    mov [rdi + rcx], al
    inc rcx
    jmp .tcv_copy
.tcv_copied:
    mov byte [rdi + rcx], 0  ; null terminate
    ; Update tab_buf_pos: $ + name + null = rcx + 2
    lea rax, [rcx + 2]
    add [tab_buf_pos], rax
    inc qword [tab_count]

.tcv_next:
    inc r12
    jmp .tcv_loop

.tcv_done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Check for subcommand completion (git, apt, cargo)
; Returns rax=1 if handled (results in tab_results), 0 if not
; ══════════════════════════════════════════════════════════════════════
check_subcommand_completion:
    push rbx
    push r12
    lea rdi, [line_buf]
    xor ecx, ecx
.csc_find_end:
    cmp rcx, [line_len]
    jge .csc_no
    cmp byte [line_buf + rcx], ' '
    je .csc_got_cmd
    inc rcx
    jmp .csc_find_end
.csc_got_cmd:
    test rcx, rcx
    jz .csc_no
    cmp rcx, 3
    jne .csc_not3
    cmp word [line_buf], 'gi'
    jne .csc_try_apt
    cmp byte [line_buf + 2], 't'
    jne .csc_try_apt
    lea rsi, [.git_subcmds]
    jmp .csc_complete
.csc_try_apt:
    cmp word [line_buf], 'ap'
    jne .csc_not3
    cmp byte [line_buf + 2], 't'
    jne .csc_not3
    lea rsi, [.apt_subcmds]
    jmp .csc_complete
.csc_not3:
    cmp rcx, 5
    jne .csc_no
    cmp dword [line_buf], 'carg'
    jne .csc_no
    cmp byte [line_buf + 4], 'o'
    jne .csc_no
    lea rsi, [.cargo_subcmds]
.csc_complete:
    mov qword [tab_count], 0
    mov qword [tab_buf_pos], 0
    lea rdi, [tab_word_buf]
    push rdi
    call strlen
    mov r12, rax
    pop rdi
.csc_scan:
    cmp byte [rsi], 0
    je .csc_end_list
    push rsi
    xor ecx, ecx
    test r12, r12
    jz .csc_match
.csc_cmp:
    cmp rcx, r12
    jge .csc_match
    movzx eax, byte [rdi + rcx]
    cmp al, [rsi + rcx]
    jne .csc_skip
    inc rcx
    jmp .csc_cmp
.csc_match:
    cmp qword [tab_count], MAX_TAB_RESULTS - 1
    jge .csc_skip
    mov rsi, [rsp]
    mov rax, [tab_buf_pos]
    lea rbx, [tab_buf + rax]
    mov rcx, [tab_count]
    mov [tab_results + rcx*8], rbx
    push rsi
.csc_copy:
    movzx eax, byte [rsi]
    mov [rbx], al
    test al, al
    jz .csc_copied
    inc rsi
    inc rbx
    jmp .csc_copy
.csc_copied:
    pop rsi
    inc qword [tab_count]
    lea rax, [rbx + 1]
    sub rax, tab_buf
    mov [tab_buf_pos], rax
.csc_skip:
    pop rsi
.csc_adv:
    cmp byte [rsi], 0
    je .csc_past_null
    inc rsi
    jmp .csc_adv
.csc_past_null:
    inc rsi
    cmp byte [rsi], 0
    jne .csc_scan
.csc_end_list:
    cmp qword [tab_count], 0
    je .csc_no
    mov rax, 1
    pop r12
    pop rbx
    ret
.csc_no:
    xor eax, eax
    pop r12
    pop rbx
    ret

.git_subcmds: db "add",0,"branch",0,"checkout",0,"clone",0,"commit",0,"diff",0,"fetch",0
              db "init",0,"log",0,"merge",0,"pull",0,"push",0,"rebase",0,"remote",0
              db "reset",0,"restore",0,"show",0,"stash",0,"status",0,"switch",0,"tag",0,0
.apt_subcmds: db "install",0,"remove",0,"update",0,"upgrade",0,"search",0,"show",0
              db "list",0,"autoremove",0,"purge",0,0
.cargo_subcmds: db "build",0,"check",0,"clean",0,"doc",0,"init",0,"new",0,"run",0
                db "test",0,"bench",0,"update",0,"publish",0,"install",0,"fmt",0,"clippy",0,0

; ══════════════════════════════════════════════════════════════════════
; :calc - integer calculator
; ══════════════════════════════════════════════════════════════════════
handle_calc:
    push rbx
    push r12
    mov r12, rdi
    lea rdi, [nick_expand_buf]
    mov rcx, 1
    xor ebx, ebx
.hcalc_build:
    mov rsi, [r12 + rcx*8]
    test rsi, rsi
    jz .hcalc_eval
    cmp rcx, 1
    je .hcalc_no_sp
    mov byte [rdi + rbx], ' '
    inc rbx
.hcalc_no_sp:
.hcalc_copy:
    movzx eax, byte [rsi]
    test al, al
    jz .hcalc_next
    mov [rdi + rbx], al
    inc rbx
    inc rsi
    jmp .hcalc_copy
.hcalc_next:
    inc rcx
    jmp .hcalc_build
.hcalc_eval:
    mov byte [rdi + rbx], 0
    test rbx, rbx
    jz .hcalc_done
    lea rsi, [nick_expand_buf]
    call calc_eval
    push rax
    lea rdi, [num_buf]
    test rax, rax
    jns .hcalc_pos
    neg rax
    mov byte [num_buf], '-'
    lea rdi, [num_buf + 1]
.hcalc_pos:
    call itoa
    pop rdx
    test rdx, rdx
    jns .hcalc_pr
    inc rax
.hcalc_pr:
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    call write_nl
.hcalc_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret

; Left-to-right integer eval: num op num op ...
; rsi = expression, returns rax
calc_eval:
    push rbx
    push r12
    push r13
    mov r12, rsi
    call .ce_num
    mov r13, rax
.ce_op:
    cmp byte [r12], ' '
    jne .ce_check
    inc r12
    jmp .ce_op
.ce_check:
    cmp byte [r12], 0
    je .ce_ret
    movzx ebx, byte [r12]
    inc r12
.ce_skip:
    cmp byte [r12], ' '
    jne .ce_num2
    inc r12
    jmp .ce_skip
.ce_num2:
    call .ce_num
    cmp bl, '+'
    je .ce_add
    cmp bl, '-'
    je .ce_sub
    cmp bl, '*'
    je .ce_mul
    cmp bl, '/'
    je .ce_div
    cmp bl, '%'
    je .ce_mod
    jmp .ce_ret
.ce_add: add r13, rax
    jmp .ce_op
.ce_sub: sub r13, rax
    jmp .ce_op
.ce_mul: imul r13, rax
    jmp .ce_op
.ce_div:
    test rax, rax
    jz .ce_ret
    xchg rax, r13
    cqo
    idiv r13
    mov r13, rax
    jmp .ce_op
.ce_mod:
    test rax, rax
    jz .ce_ret
    xchg rax, r13
    cqo
    idiv r13
    mov r13, rdx
    jmp .ce_op
.ce_ret:
    mov rax, r13
    pop r13
    pop r12
    pop rbx
    ret
.ce_num:
    xor eax, eax
    xor ecx, ecx
    cmp byte [r12], '-'
    jne .cen_loop
    mov ecx, 1
    inc r12
.cen_loop:
    movzx edx, byte [r12]
    sub dl, '0'
    js .cen_done
    cmp dl, 9
    ja .cen_done
    imul rax, 10
    movzx edx, dl
    add rax, rdx
    inc r12
    jmp .cen_loop
.cen_done:
    test ecx, ecx
    jz .cen_ret
    neg rax
.cen_ret:
    ret

; ══════════════════════════════════════════════════════════════════════
; :stats - command frequency from history
; ══════════════════════════════════════════════════════════════════════
handle_stats:
    push rbx
    push r12
    push r13
    mov qword [cmd_freq_count], 0
    xor r12d, r12d
.hs_loop:
    cmp r12, [hist_count]
    jge .hs_display
    mov rsi, [hist_lines + r12*8]
    test rsi, rsi
    jz .hs_next
    lea rdi, [search_buf]
    xor ecx, ecx
.hs_cmd:
    movzx eax, byte [rsi + rcx]
    test al, al
    jz .hs_got
    cmp al, ' '
    je .hs_got
    mov [rdi + rcx], al
    inc rcx
    cmp rcx, 250
    jge .hs_got
    jmp .hs_cmd
.hs_got:
    mov byte [rdi + rcx], 0
    test rcx, rcx
    jz .hs_next
    xor r13d, r13d
.hs_find:
    cmp r13, [cmd_freq_count]
    jge .hs_add
    push r13
    mov rdi, [cmd_freq_names + r13*8]
    lea rsi, [search_buf]
    call strcmp
    pop r13
    test rax, rax
    jz .hs_inc
    inc r13
    jmp .hs_find
.hs_inc:
    inc qword [cmd_freq_counts + r13*8]
    jmp .hs_next
.hs_add:
    cmp r13, 127
    jge .hs_next
    lea rdi, [cmd_freq_storage]
    test r13, r13
    jz .hs_store
    mov rdi, [cmd_freq_names + r13*8 - 8]
    push rax
    call strlen
    add rdi, rax
    inc rdi
    pop rax
.hs_store:
    mov [cmd_freq_names + r13*8], rdi
    lea rsi, [search_buf]
    call strcpy_rsi_rdi
    mov qword [cmd_freq_counts + r13*8], 1
    inc qword [cmd_freq_count]
.hs_next:
    inc r12
    jmp .hs_loop
.hs_display:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hs_hdr]
    mov rdx, .hs_hdr_len
    syscall
    xor r12d, r12d
.hs_show:
    cmp r12, 20
    jge .hs_end
    xor r13d, r13d
    mov rbx, -1
    xor ecx, ecx
.hs_max:
    cmp r13, [cmd_freq_count]
    jge .hs_best
    mov rax, [cmd_freq_counts + r13*8]
    cmp rax, rcx
    jle .hs_mx_next
    mov rcx, rax
    mov rbx, r13
.hs_mx_next:
    inc r13
    jmp .hs_max
.hs_best:
    cmp rbx, -1
    je .hs_end
    push rbx
    mov rax, [cmd_freq_counts + rbx*8]
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hs_sp]
    mov rdx, 2
    syscall
    mov rbx, [rsp]
    mov rsi, [cmd_freq_names + rbx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rbx, [rsp]
    mov rsi, [cmd_freq_names + rbx*8]
    syscall
    call write_nl
    pop rbx
    mov qword [cmd_freq_counts + rbx*8], 0
    inc r12
    jmp .hs_show
.hs_end:
    mov qword [last_status], 0
    pop r13
    pop r12
    pop rbx
    ret
.hs_hdr: db "Top commands:", 10
.hs_hdr_len equ $ - .hs_hdr
.hs_sp: db "  "

; ══════════════════════════════════════════════════════════════════════
; :validate [pattern = action | -N | --templates]
; ══════════════════════════════════════════════════════════════════════
handle_validate:
    push rbx
    push r12
    mov r12, rdi
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hv_list
    cmp byte [rdi], '-'
    je .hv_delete
    ; Add: pattern = action
    lea rbx, [nick_expand_buf]
    mov rcx, 1
    xor eax, eax
.hv_build:
    mov rsi, [r12 + rcx*8]
    test rsi, rsi
    jz .hv_done
    cmp byte [rsi], '='
    je .hv_eq
    test rax, rax
    jz .hv_nsp
    mov byte [rbx + rax], ' '
    inc rax
.hv_nsp:
.hv_cpa:
    movzx edx, byte [rsi]
    test dl, dl
    jz .hv_cpa_d
    mov [rbx + rax], dl
    inc rax
    inc rsi
    jmp .hv_cpa
.hv_cpa_d:
    inc rcx
    jmp .hv_build
.hv_eq:
    mov byte [rbx + rax], 0
    inc rcx
    mov rsi, [r12 + rcx*8]
    test rsi, rsi
    jz .hv_done
    mov rax, [valid_count]
    cmp rax, 31
    jge .hv_done
    ; Store pattern
    lea rdi, [valid_storage]
    test rax, rax
    jz .hv_sp
    mov rdi, [valid_patterns + rax*8 - 8]
    push rax
    call strlen
    add rdi, rax
    inc rdi
    pop rax
.hv_sp:
    mov [valid_patterns + rax*8], rdi
    push rsi
    push rax
    lea rsi, [nick_expand_buf]
.hv_cpp:
    movzx edx, byte [rsi]
    mov [rdi], dl
    test dl, dl
    jz .hv_cpd
    inc rsi
    inc rdi
    jmp .hv_cpp
.hv_cpd:
    pop rax
    pop rsi
    cmp byte [rsi], 'b'
    je .hv_blk
    cmp byte [rsi], 'c'
    je .hv_cfm
    mov byte [valid_actions + rax], 0
    jmp .hv_vinc
.hv_cfm: mov byte [valid_actions + rax], 1
    jmp .hv_vinc
.hv_blk: mov byte [valid_actions + rax], 2
.hv_vinc:
    inc qword [valid_count]
    jmp .hv_done
.hv_delete:
    inc rdi
    cmp byte [rdi], '-'
    je .hv_tmpl
    call parse_int
    dec rax
    cmp rax, [valid_count]
    jge .hv_done
    mov rcx, rax
    mov rdx, [valid_count]
    dec rdx
    mov [valid_count], rdx
.hv_ds:
    cmp rcx, rdx
    jge .hv_done
    mov rbx, [valid_patterns + rcx*8 + 8]
    mov [valid_patterns + rcx*8], rbx
    movzx ebx, byte [valid_actions + rcx + 1]
    mov [valid_actions + rcx], bl
    inc rcx
    jmp .hv_ds
.hv_tmpl:
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hv_tt]
    mov rdx, .hv_tt_len
    syscall
    jmp .hv_done
.hv_list:
    xor ecx, ecx
.hv_ll:
    cmp rcx, [valid_count]
    jge .hv_done
    push rcx
    mov rax, rcx
    inc rax
    lea rdi, [num_buf]
    call itoa
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [num_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hv_dot]
    mov rdx, 2
    syscall
    mov rcx, [rsp]
    mov rsi, [valid_patterns + rcx*8]
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    mov rsi, [valid_patterns + rcx*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [nick_arrow]
    mov rdx, 3
    syscall
    mov rcx, [rsp]
    movzx eax, byte [valid_actions + rcx]
    lea rsi, [.hv_w]
    test al, al
    jz .hv_pa
    lea rsi, [.hv_c]
    cmp al, 1
    je .hv_pa
    lea rsi, [.hv_b]
.hv_pa:
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 1
    mov rcx, [rsp]
    syscall
    call write_nl
    pop rcx
    inc rcx
    jmp .hv_ll
.hv_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret
.hv_dot: db ". "
.hv_w: db "warn", 0
.hv_c: db "confirm", 0
.hv_b: db "block", 0
.hv_tt: db "Examples:", 10, "  :validate rm -rf = confirm", 10
        db "  :validate DROP TABLE = block", 10
.hv_tt_len equ $ - .hv_tt

; ══════════════════════════════════════════════════════════════════════
; Source a file: read it, execute each line
; rdi = path to file
; ══════════════════════════════════════════════════════════════════════
source_file:
    push rbx
    push r12
    push r13

    ; Open file
    mov rax, SYS_OPEN
    xor esi, esi             ; O_RDONLY
    xor edx, edx
    syscall
    test rax, rax
    js .sf_done              ; file not found, skip silently

    mov rbx, rax             ; fd
    ; Read into session_buf (reuse)
    mov rax, SYS_READ
    mov rdi, rbx
    lea rsi, [session_buf]
    mov rdx, 16383
    syscall
    push rax                 ; bytes read
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    pop rax
    test rax, rax
    jle .sf_done

    mov byte [session_buf + rax], 0

    ; Execute line by line
    lea r12, [session_buf]
.sf_next_line:
    cmp byte [r12], 0
    je .sf_done
    ; Skip blank lines and comments
    cmp byte [r12], 10
    je .sf_skip_nl
    cmp byte [r12], '#'
    je .sf_skip_comment

    ; Find end of line
    mov r13, r12
.sf_find_eol:
    cmp byte [r13], 0
    je .sf_got_line
    cmp byte [r13], 10
    je .sf_got_line
    inc r13
    jmp .sf_find_eol
.sf_got_line:
    ; Save and null-terminate
    movzx ebx, byte [r13]
    mov byte [r13], 0
    ; Copy line to line_buf
    lea rdi, [line_buf]
    mov rsi, r12
    xor ecx, ecx
.sf_copy:
    mov al, [rsi + rcx]
    mov [rdi + rcx], al
    test al, al
    jz .sf_exec
    inc rcx
    jmp .sf_copy
.sf_exec:
    mov [line_len], rcx
    ; Check if line starts with "export " - handle directly to avoid ; splitting
    cmp dword [line_buf], 'expo'
    jne .sf_normal_exec
    cmp word [line_buf + 4], 'rt'
    jne .sf_normal_exec
    cmp byte [line_buf + 6], ' '
    jne .sf_normal_exec
    ; Direct export: pass VAR=VALUE to env_set_entry
    lea rdi, [line_buf + 7]
    push r12
    push r13
    push rbx
    call env_set_entry
    jmp .sf_exec_done

.sf_normal_exec:
    ; Expand and execute
    push r12
    push r13
    push rbx
    mov rdi, line_buf        ; expanded per command by the chain runner
    call execute_chained_line
.sf_exec_done:
    pop rbx
    pop r13
    pop r12
    ; Restore newline
    mov [r13], bl
    cmp bl, 10
    jne .sf_done
    lea r12, [r13 + 1]
    jmp .sf_next_line

.sf_skip_nl:
    inc r12
    jmp .sf_next_line
.sf_skip_comment:
    ; Skip to next line
.sf_skip_to_nl:
    cmp byte [r12], 0
    je .sf_done
    cmp byte [r12], 10
    je .sf_skip_nl
    inc r12
    jmp .sf_skip_to_nl

.sf_done:
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Right prompt: show command duration on the right side of the terminal
; Called after command execution if rprompt is enabled
; ══════════════════════════════════════════════════════════════════════
show_rprompt:
    push rbx
    push r12
    push r13

    cmp qword [is_tty], 0
    je .rp_done
    test qword [config_flags], (1 << CFG_RPROMPT)
    jz .rp_done
    cmp qword [term_width], 0
    je .rp_done
    cmp qword [term_width], 60
    jl .rp_done

    ; Get current time (epoch seconds)
    sub rsp, 16
    mov rax, SYS_CLOCK_GETTIME
    xor edi, edi             ; CLOCK_REALTIME = 0
    mov rsi, rsp
    syscall
    mov rax, [rsp]           ; epoch seconds
    add rsp, 16

    ; Convert to HH:MM (UTC+local via TZ offset)
    ; Get timezone offset from TZ or default to UTC
    ; Simple approach: use /etc/localtime via libc... too complex
    ; Instead: read the current offset from the file system
    ; Simpler: compute UTC time, users can set TZ
    ; Actually, just compute hours and minutes from epoch
    ; seconds_today = epoch % 86400
    xor edx, edx
    mov rcx, 86400
    div rcx                  ; rdx = seconds since midnight UTC
    mov rax, rdx

    ; Apply local timezone offset (check TZ env var for offset)
    ; For simplicity, check for a cached tz_offset
    add rax, [tz_offset]
    ; Handle negative/overflow
    cmp rax, 86400
    jl .rp_tz_ok
    sub rax, 86400
.rp_tz_ok:
    test rax, rax
    jns .rp_tz_pos
    add rax, 86400
.rp_tz_pos:

    ; hours = secs / 3600, minutes = (secs % 3600) / 60
    xor edx, edx
    mov rcx, 3600
    div rcx                  ; rax = hours, rdx = remaining seconds
    mov r12, rax             ; hours
    mov rax, rdx
    xor edx, edx
    mov rcx, 60
    div rcx                  ; rax = minutes
    mov r13, rax             ; minutes

    ; Build rprompt string in rprompt_buf
    lea rdi, [rprompt_buf]
    xor ebx, ebx             ; output position

    ; HH:MM
    mov rax, r12
    cmp rax, 10
    jge .rp_h2
    mov byte [rdi + rbx], '0'
    inc rbx
.rp_h2:
    push rdi
    lea rdi, [num_buf]
    call itoa
    pop rdi
    lea rsi, [num_buf]
    xor ecx, ecx
.rp_cp_h:
    cmp ecx, eax
    jge .rp_cp_h_done
    movzx edx, byte [rsi + rcx]
    mov [rdi + rbx], dl
    inc rbx
    inc ecx
    jmp .rp_cp_h
.rp_cp_h_done:
    mov byte [rdi + rbx], ':'
    inc rbx
    mov rax, r13
    cmp rax, 10
    jge .rp_m2
    mov byte [rdi + rbx], '0'
    inc rbx
.rp_m2:
    push rdi
    lea rdi, [num_buf]
    call itoa
    pop rdi
    lea rsi, [num_buf]
    xor ecx, ecx
.rp_cp_m:
    cmp ecx, eax
    jge .rp_cp_m_done
    movzx edx, byte [rsi + rcx]
    mov [rdi + rbx], dl
    inc rbx
    inc ecx
    jmp .rp_cp_m
.rp_cp_m_done:

    ; Add duration if command took > 1 second
    mov rax, [cmd_end_time]
    sub rax, [cmd_start_time]
    cmp rax, 1
    jl .rp_display
    mov r12, rax
    ; Add space + duration
    mov byte [rdi + rbx], ' '
    inc rbx
    cmp r12, 60
    jl .rp_dur_secs
    ; Minutes + seconds
    mov rax, r12
    xor edx, edx
    mov rcx, 60
    div rcx
    push rdx
    push rdi
    lea rdi, [num_buf]
    call itoa
    pop rdi
    lea rsi, [num_buf]
    xor ecx, ecx
.rp_cp_dm:
    cmp ecx, eax
    jge .rp_cp_dm_done
    movzx edx, byte [rsi + rcx]
    mov [rdi + rbx], dl
    inc rbx
    inc ecx
    jmp .rp_cp_dm
.rp_cp_dm_done:
    mov byte [rdi + rbx], 'm'
    inc rbx
    pop rax
    push rdi
    lea rdi, [num_buf]
    call itoa
    pop rdi
    lea rsi, [num_buf]
    xor ecx, ecx
.rp_cp_ds:
    cmp ecx, eax
    jge .rp_cp_ds_done
    movzx edx, byte [rsi + rcx]
    mov [rdi + rbx], dl
    inc rbx
    inc ecx
    jmp .rp_cp_ds
.rp_cp_ds_done:
    mov byte [rdi + rbx], 's'
    inc rbx
    jmp .rp_display
.rp_dur_secs:
    mov rax, r12
    push rdi
    lea rdi, [num_buf]
    call itoa
    pop rdi
    lea rsi, [num_buf]
    xor ecx, ecx
.rp_cp_s:
    cmp ecx, eax
    jge .rp_cp_s_done
    movzx edx, byte [rsi + rcx]
    mov [rdi + rbx], dl
    inc rbx
    inc ecx
    jmp .rp_cp_s
.rp_cp_s_done:
    mov byte [rdi + rbx], 's'
    inc rbx

.rp_display:
    ; Save cursor
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.rp_save]
    mov rdx, 3                   ; ESC[s = 3 bytes
    syscall
    ; Build positioning + color + text + reset + restore in rprompt_buf area
    ; Move content to after the positioning escape
    ; First, calculate column: term_width - rbx
    mov rax, [term_width]
    sub rax, rbx
    ; Build ESC[{col}G + color + content + reset + restore
    lea rdi, [rprompt_buf + 128] ; use second half as final output
    mov byte [rdi], 27
    mov byte [rdi + 1], '['
    add rdi, 2
    push rbx
    push rdi
    lea rdi, [num_buf]
    call itoa
    pop rdi
    lea rsi, [num_buf]
    xor ecx, ecx
.rp_cp_col:
    cmp ecx, eax
    jge .rp_cp_col_done
    movzx edx, byte [rsi + rcx]
    mov [rdi + rcx], dl
    inc ecx
    jmp .rp_cp_col
.rp_cp_col_done:
    add rdi, rax
    mov byte [rdi], 'G'
    inc rdi
    ; Stamp color from settings
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    mov byte [rdi+2], '3'
    mov byte [rdi+3], '8'
    mov byte [rdi+4], ';'
    mov byte [rdi+5], '5'
    mov byte [rdi+6], ';'
    add rdi, 7
    ; Convert color_settings[C_STAMP] to digits
    movzx eax, byte [color_settings + C_STAMP]
    push rdi
    call itoa
    pop rdi
    add rdi, rax
    mov byte [rdi], 'm'
    inc rdi
    ; Copy rprompt text
    pop rbx
    lea rsi, [rprompt_buf]
    xor ecx, ecx
.rp_copy_text:
    cmp rcx, rbx
    jge .rp_copy_text_done
    movzx eax, byte [rsi + rcx]
    mov [rdi], al
    inc rdi
    inc rcx
    jmp .rp_copy_text
.rp_copy_text_done:
    ; Reset + restore cursor (ESC[u, not ESC8, to avoid clobbering prompt save)
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    mov byte [rdi+2], '0'
    mov byte [rdi+3], 'm'
    add rdi, 4
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    mov byte [rdi+2], 'u'
    add rdi, 3
    ; Write it all
    mov rdx, rdi
    lea rsi, [rprompt_buf + 128]
    sub rdx, rsi
    mov rax, SYS_WRITE
    mov rdi, 1
    syscall

.rp_done:
    pop r13
    pop r12
    pop rbx
    ret

.rp_save: db 27, '[', 's'   ; ESC[s = save cursor (ANSI, separate from ESC7)

; ══════════════════════════════════════════════════════════════════════
; Auto-correct: suggest similar commands on "command not found"
; Uses simple Levenshtein-like comparison (first char match + length)
; rdi = command that was not found
; ══════════════════════════════════════════════════════════════════════
suggest_correction:
    push rbx
    push r12
    push r13
    push r14
    push r15

    test qword [config_flags], (1 << CFG_AUTO_CORRECT)
    jz .sugc_done

    mov r12, rdi             ; failed command
    mov rdi, r12
    call strlen
    mov r13, rax             ; failed cmd length
    cmp r13, 1
    jle .sugc_done           ; too short to suggest

    ; Search PATH for similar commands
    ; Simple heuristic: same first char, length within 2
    lea rdi, [env_array]
    call find_env_path
    test rax, rax
    jnz .sugc_have_path
    lea rax, [default_path]
.sugc_have_path:
    mov r14, rax             ; PATH
    xor r15d, r15d             ; found count

    ; Print "bare: command not found, did you mean:"
    ; (caller already printed the error)

.sugc_next_dir:
    cmp byte [r14], 0
    je .sugc_end
    ; Extract dir from PATH
    lea rdi, [path_buf]
    mov rsi, r14
.sugc_cp_dir:
    movzx eax, byte [rsi]
    test al, al
    jz .sugc_dir_end
    cmp al, ':'
    je .sugc_dir_end
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .sugc_cp_dir
.sugc_dir_end:
    mov byte [rdi], 0
    mov r14, rsi
    cmp byte [r14], ':'
    jne .sugc_scan_dir
    inc r14

.sugc_scan_dir:
    mov rax, SYS_OPEN
    lea rdi, [path_buf]
    mov rsi, O_RDONLY | O_DIRECTORY
    xor edx, edx
    syscall
    test rax, rax
    js .sugc_next_dir
    push rax                 ; fd

.sugc_read:
    mov rax, SYS_GETDENTS64
    mov rdi, [rsp]
    lea rsi, [tab_dir_buf]
    mov rdx, 4096
    syscall
    test rax, rax
    jle .sugc_close

    xor ecx, ecx
.sugc_entry:
    cmp rcx, rax
    jge .sugc_read
    lea rsi, [tab_dir_buf + rcx]
    movzx edx, word [rsi + DIRENT64_D_RECLEN]
    lea rdi, [rsi + DIRENT64_D_NAME]
    push rax
    push rcx
    push rdx
    ; Check: first char matches and length within 2
    movzx eax, byte [rdi]
    movzx ebx, byte [r12]
    cmp al, bl
    jne .sugc_skip
    ; Check length
    push rdi
    call strlen
    pop rdi
    mov rbx, rax
    sub rbx, r13             ; length diff
    ; abs(diff)
    jns .sugc_pos
    neg rbx
.sugc_pos:
    cmp rbx, 2
    jg .sugc_skip
    ; Potential match, print it
    cmp r15, 3
    jge .sugc_skip           ; max 3 suggestions
    test r15, r15
    jnz .sugc_not_first
    ; Print header
    push rdi
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.sugc_header]
    mov rdx, .sugc_header_len
    syscall
    call log_write_buf
    pop rdi
.sugc_not_first:
    push rdi
    mov rdi, rdi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, 2
    mov rsi, [rsp]
    syscall
    call log_write_buf
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.sugc_sep]
    mov rdx, 2
    syscall
    call log_write_buf
    pop rdi
    inc r15
.sugc_skip:
    pop rdx
    pop rcx
    pop rax
    add rcx, rdx
    jmp .sugc_entry

.sugc_close:
    mov rax, SYS_CLOSE
    pop rdi
    syscall
    jmp .sugc_next_dir

.sugc_end:
    test r15, r15
    jz .sugc_done
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [newline]
    mov rdx, 1
    syscall
    call log_write_buf
.sugc_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.sugc_header: db "  Did you mean: "
.sugc_header_len equ $ - .sugc_header
.sugc_sep: db "  "

; ══════════════════════════════════════════════════════════════════════
; Fuzzy match: check if all chars of query appear in order in candidate
; rdi = candidate string, rsi = query string
; Returns rax = 1 if fuzzy match, 0 if not
; ══════════════════════════════════════════════════════════════════════
fuzzy_match:
    push rbx
.fm_loop:
    movzx eax, byte [rsi]
    test al, al
    jz .fm_yes               ; all query chars matched
    movzx ebx, byte [rdi]
    test bl, bl
    jz .fm_no                ; candidate ended before query
    cmp al, bl
    jne .fm_skip
    inc rsi                  ; matched, advance query
.fm_skip:
    inc rdi                  ; always advance candidate
    jmp .fm_loop
.fm_yes:
    mov rax, 1
    pop rbx
    ret
.fm_no:
    xor eax, eax
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Session management: :save_session, :load_session, :list_sessions, :delete_session
; Sessions stored as ~/.bare/sessions/<name>.bare
; ══════════════════════════════════════════════════════════════════════

; :save_session name - save current state
handle_save_session:
    push rbx
    push r12
    mov r12, rdi             ; argv array
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hss_usage

    ; Build path: ~/.bare/sessions/<name>.bare
    call build_session_path
    ; rax = path in suggestion_buf

    ; Create directories (~/.bare/sessions/)
    push rax
    call ensure_dir
    pop rax

    ; Open file for writing
    mov rdi, rax
    mov rax, SYS_OPEN
    mov rsi, O_WRONLY | O_CREAT | O_TRUNC
    mov rdx, 0o644
    syscall
    test rax, rax
    js .hss_err
    mov rbx, rax             ; fd

    ; Write current directory
    mov rax, SYS_WRITE
    mov rdi, rbx
    lea rsi, [.hss_cwd_tag]
    mov rdx, 4
    syscall
    lea rdi, [cwd_buf]
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, rbx
    lea rsi, [cwd_buf]
    syscall
    mov rax, SYS_WRITE
    mov rdi, rbx
    lea rsi, [newline]
    mov rdx, 1
    syscall

    ; Write last 50 history entries
    mov rax, [hist_count]
    mov rcx, rax
    sub rcx, 50
    jns .hss_hist_start
    xor ecx, ecx
.hss_hist_start:
.hss_hist_loop:
    cmp rcx, [hist_count]
    jge .hss_close
    push rcx
    mov rax, SYS_WRITE
    mov rdi, rbx
    lea rsi, [.hss_hist_tag]
    mov rdx, 5
    syscall
    mov rcx, [rsp]
    mov rsi, [hist_lines + rcx*8]
    test rsi, rsi
    jz .hss_hist_next
    mov rdi, rsi
    call strlen
    mov rdx, rax
    mov rax, SYS_WRITE
    mov rdi, rbx
    mov rcx, [rsp]
    mov rsi, [hist_lines + rcx*8]
    syscall
    mov rax, SYS_WRITE
    mov rdi, rbx
    lea rsi, [newline]
    mov rdx, 1
    syscall
.hss_hist_next:
    pop rcx
    inc rcx
    jmp .hss_hist_loop

.hss_close:
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hss_saved_msg]
    mov rdx, .hss_saved_len
    syscall
    jmp .hss_done

.hss_usage:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.hss_usage_msg]
    mov rdx, .hss_usage_len
    syscall
    call log_write_buf
    jmp .hss_done
.hss_err:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.hss_err_msg]
    mov rdx, .hss_err_len
    syscall
    call log_write_buf
.hss_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret

.hss_cwd_tag: db "cwd="
.hss_hist_tag: db "hist="
.hss_saved_msg: db "Session saved", 10
.hss_saved_len equ $ - .hss_saved_msg
.hss_usage_msg: db "usage: :save_session <name>", 10
.hss_usage_len equ $ - .hss_usage_msg
.hss_err_msg: db "bare: failed to save session", 10
.hss_err_len equ $ - .hss_err_msg

; Build session file path: ~/.bare/sessions/<name>.bare -> suggestion_buf
; rdi = session name
; Returns rax = pointer to path in suggestion_buf
build_session_path:
    push rbx
    push r12
    mov r12, rdi             ; name
    ; Get HOME
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .bsp_fail
    ; Build path
    lea rdi, [suggestion_buf]
    mov rsi, rax
.bsp_cp_home:
    mov cl, [rsi]
    mov [rdi], cl
    test cl, cl
    jz .bsp_append
    inc rsi
    inc rdi
    jmp .bsp_cp_home
.bsp_append:
    ; /.bare/sessions/
    ; Write char by char to avoid NASM string size issues
    mov byte [rdi], '/'
    mov byte [rdi+1], '.'
    mov byte [rdi+2], 'b'
    mov byte [rdi+3], 'a'
    mov byte [rdi+4], 'r'
    mov byte [rdi+5], 'e'
    mov byte [rdi+6], '/'
    mov byte [rdi+7], 's'
    mov byte [rdi+8], 'e'
    mov byte [rdi+9], 's'
    mov byte [rdi+10], 's'
    mov byte [rdi+11], 'i'
    mov byte [rdi+12], 'o'
    mov byte [rdi+13], 'n'
    mov byte [rdi+14], 's'
    mov byte [rdi+15], '/'
    add rdi, 16
    ; Copy name
    mov rsi, r12
.bsp_cp_name:
    mov cl, [rsi]
    test cl, cl
    jz .bsp_suffix
    mov [rdi], cl
    inc rsi
    inc rdi
    jmp .bsp_cp_name
.bsp_suffix:
    ; .bare extension
    mov dword [rdi], '.bar'
    mov byte [rdi+4], 'e'
    mov byte [rdi+5], 0
    lea rax, [suggestion_buf]
    pop r12
    pop rbx
    ret
.bsp_fail:
    xor eax, eax
    pop r12
    pop rbx
    ret

; Ensure directory exists (mkdir -p simple)
; rdi = path (must be absolute)
ensure_dir:
    push rbx
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .ed_done
    ; Build ~/.bare
    lea rdi, [path_buf]
    mov rsi, rax
.ed_cp:
    mov cl, [rsi]
    mov [rdi], cl
    test cl, cl
    jz .ed_mk1
    inc rsi
    inc rdi
    jmp .ed_cp
.ed_mk1:
    mov dword [rdi], '/.ba'
    mov word [rdi+4], 're'
    mov byte [rdi+6], 0
    mov rax, 83              ; SYS_MKDIR
    lea rdi, [path_buf]
    mov rsi, 0o755
    syscall
    ; ~/.bare/sessions
    lea rdi, [path_buf]
    call strlen
    lea rdi, [path_buf + rax]
    mov rax, '/sess'
    mov [rdi], rax
    mov dword [rdi+5], 'ions'
    mov byte [rdi+9], 0
    mov rax, 83
    lea rdi, [path_buf]
    mov rsi, 0o755
    syscall
.ed_done:
    pop rbx
    ret

; :load_session name
handle_load_session:
    push rbx
    push r12
    mov r12, rdi
    mov rdi, [r12 + 8]
    test rdi, rdi
    jz .hls_usage
    call build_session_path
    test rax, rax
    jz .hls_err
    ; Source the session file
    mov rdi, rax
    call source_file
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [.hls_loaded]
    mov rdx, .hls_loaded_len
    syscall
    jmp .hls_done
.hls_usage:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.hls_usage_msg]
    mov rdx, .hls_usage_len
    syscall
    call log_write_buf
    jmp .hls_done
.hls_err:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [.hls_err_msg]
    mov rdx, .hls_err_len
    syscall
    call log_write_buf
.hls_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret
.hls_loaded: db "Session loaded", 10
.hls_loaded_len equ $ - .hls_loaded
.hls_usage_msg: db "usage: :load_session <name>", 10
.hls_usage_len equ $ - .hls_usage_msg
.hls_err_msg: db "bare: session not found", 10
.hls_err_len equ $ - .hls_err_msg

; :list_sessions - list saved sessions by scanning ~/.bare/sessions/
handle_list_sessions:
    push rbx
    push r12
    ; Build path
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .hlss_done
    lea rdi, [path_buf]
    mov rsi, rax
.hlss_cp:
    mov cl, [rsi]
    mov [rdi], cl
    test cl, cl
    jz .hlss_append
    inc rsi
    inc rdi
    jmp .hlss_cp
.hlss_append:
    lea rsi, [.hlss_suffix]
.hlss_cps:
    mov cl, [rsi]
    mov [rdi], cl
    test cl, cl
    jz .hlss_open
    inc rsi
    inc rdi
    jmp .hlss_cps
.hlss_open:
    mov rax, SYS_OPEN
    lea rdi, [path_buf]
    mov rsi, O_RDONLY | O_DIRECTORY
    xor edx, edx
    syscall
    test rax, rax
    js .hlss_done
    mov rbx, rax             ; fd
.hlss_read:
    mov rax, SYS_GETDENTS64
    mov rdi, rbx
    lea rsi, [tab_dir_buf]
    mov rdx, 4096
    syscall
    test rax, rax
    jle .hlss_close
    mov r12, rax             ; bytes read
    xor ecx, ecx
.hlss_entry:
    cmp rcx, r12
    jge .hlss_read
    lea rsi, [tab_dir_buf + rcx]
    movzx edx, word [rsi + DIRENT64_D_RECLEN]
    push rcx
    push rdx
    lea rdi, [rsi + DIRENT64_D_NAME]
    ; Skip . and ..
    cmp byte [rdi], '.'
    je .hlss_skip
    ; Print name (strip .bare extension if present)
    call strlen
    mov rdx, rax
    cmp rdx, 5
    jl .hlss_print
    ; Check if ends with .bare
    sub rdx, 5
.hlss_print:
    mov rax, SYS_WRITE
    push rdi
    mov rsi, rdi
    mov rdi, 1
    syscall
    pop rdi
    call write_nl
.hlss_skip:
    pop rdx
    pop rcx
    add rcx, rdx
    jmp .hlss_entry
.hlss_close:
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
.hlss_done:
    mov qword [last_status], 0
    pop r12
    pop rbx
    ret
.hlss_suffix: db "/.bare/sessions", 0

; ══════════════════════════════════════════════════════════════════════
; Plugin system: try to run ~/.bare/plugins/<name>
; rdi = command name (without leading ':')
; r12 = argv array (from check_builtin)
; Returns rax = 1 if plugin was found and executed, 0 if not
; ══════════════════════════════════════════════════════════════════════
try_run_plugin:
    push rbx
    push r12
    push r13
    push r14
    mov r13, rdi             ; command name
    mov r14, r12             ; argv array

    ; Build path: $HOME/.bare/plugins/<name>
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .trp_no

    ; Copy HOME to path_buf
    lea rdi, [path_buf]
    mov rsi, rax
    call strcpy_rsi_rdi

    ; Append /.bare/plugins/
    lea rdi, [path_buf]
    call strlen
    lea rdi, [path_buf + rax]
    lea rsi, [plugin_suffix]
    call strcpy_rsi_rdi

    ; Append command name
    lea rdi, [path_buf]
    call strlen
    lea rdi, [path_buf + rax]
    mov rsi, r13
    call strcpy_rsi_rdi

    ; Check if file exists (stat)
    sub rsp, 144
    mov rax, SYS_STAT
    lea rdi, [path_buf]
    mov rsi, rsp
    syscall
    add rsp, 144
    test rax, rax
    js .trp_no                ; file doesn't exist

    ; File exists. Fork and exec it.
    ; Build argv: [path, arg1, arg2, ..., NULL]
    ; argv[0] = path_buf, argv[1..] = r14[8..] (skip the :cmd)
    call enable_cooked_mode

    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .trp_child
    js .trp_no

    ; Parent: wait for child
    mov rbx, rax
    sub rsp, 16
    mov rdi, rbx
    lea rsi, [rsp]
    mov edx, WUNTRACED
    xor r10d, r10d
    call wait4_retry
    ; Extract exit status
    mov eax, [rsp]
    call decode_wait_status
    mov [last_status], rax
    add rsp, 16
    call post_child_restore
    call enable_raw_mode
    mov rax, 1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.trp_child:
    ; Restore signals
    call restore_child_signals
    ; Build argv on stack: [path, original_args..., NULL]
    ; Count args from r14 (skip argv[0] which is the :cmd)
    xor ecx, ecx
    mov rsi, r14
.trp_count:
    mov rax, [rsi + rcx*8]
    test rax, rax
    jz .trp_counted
    inc rcx
    jmp .trp_count
.trp_counted:
    ; rcx = total original args (including :cmd)
    ; New argv: path + args[1..] + NULL = rcx entries
    ; Allocate on stack
    lea rax, [rcx + 1]       ; +1 for NULL
    shl rax, 3
    sub rsp, rax
    ; argv[0] = path
    lea rax, [path_buf]
    mov [rsp], rax
    ; Copy remaining args (skip :cmd which is argv[0])
    mov rdx, 1               ; source index (skip :cmd)
    mov rbx, 1               ; dest index
.trp_copy_args:
    cmp rdx, rcx
    jge .trp_args_done
    mov rax, [r14 + rdx*8]
    mov [rsp + rbx*8], rax
    inc rdx
    inc rbx
    jmp .trp_copy_args
.trp_args_done:
    mov qword [rsp + rbx*8], 0  ; NULL terminator

    ; execve(path, argv, env)
    mov rax, SYS_EXECVE
    lea rdi, [path_buf]
    mov rsi, rsp
    lea rdx, [env_array]
    syscall
    ; exec failed
    mov rax, SYS_EXIT
    mov edi, 127
    syscall

.trp_no:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ══════════════════════════════════════════════════════════════════════
; Check if git working tree is dirty (uncommitted changes)
; Compares .git/index mtime with HEAD commit ref mtime
; Returns: rax = 1 if dirty, 0 if clean
; ══════════════════════════════════════════════════════════════════════
; check_git_dirty: hybrid approach
; 1. Quick stat check (index vs ref mtime) - always
; 2. Fork "git status --porcelain" every 5 seconds - if git_status_fork enabled
; Returns: rax = 1 if dirty, 0 if clean
check_git_dirty:
    push rbx
    push r12
    sub rsp, 288

    ; Invalidate cache if repo root changed
    lea rdi, [git_root_buf]
    lea rsi, [git_root_prev]
    call strcmp
    test rax, rax
    jz .cgd_same_repo
    ; Different repo: reset cache, save new root
    mov byte [git_status_cached], 0
    mov qword [git_status_cache_time], 0
    lea rdi, [git_root_prev]
    lea rsi, [git_root_buf]
    call strcpy_rsi_rdi
.cgd_same_repo:

    ; Quick stat check first (free, no fork)
    ; Build full path: git_root_buf + /.git/index
    lea rdi, [path_buf]
    lea rsi, [git_root_buf]
    cmp byte [rsi], 0
    je .cgd_clean             ; no git root known
    call strcpy_rsi_rdi
    lea rdi, [path_buf + rax]
    lea rsi, [.cgd_index]
    call strcpy_rsi_rdi
    lea rdi, [path_buf]
    mov rsi, rsp
    mov rax, SYS_STAT
    syscall
    test rax, rax
    js .cgd_clean

    mov r12, [rsp + 88]       ; index mtime

    ; Build ref path: git_root_buf + /.git/refs/heads/<branch>
    lea rdi, [path_buf]
    lea rsi, [git_root_buf]
    call strcpy_rsi_rdi
    lea rdi, [path_buf + rax]
    lea rsi, [.cgd_refs_prefix]
    call strcpy_rsi_rdi
    lea rdi, [path_buf + rax]
    ; recalculate full offset
    lea rdi, [path_buf]
    call strlen
    lea rdi, [path_buf + rax]
    lea rsi, [git_branch_buf]
.cgd_cp_branch:
    mov al, [rsi]
    test al, al
    jz .cgd_branch_done
    cmp al, 10
    je .cgd_branch_done
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .cgd_cp_branch
.cgd_branch_done:
    mov byte [rdi], 0

    lea rdi, [path_buf]
    lea rsi, [rsp + 144]
    mov rax, SYS_STAT
    syscall
    test rax, rax
    js .cgd_try_fork          ; no ref, check via fork

    mov rbx, [rsp + 144 + 88]
    cmp r12, rbx
    jg .cgd_dirty             ; index newer = staged changes, definitely dirty

    ; Stat says clean. Check fork cache if enabled.
.cgd_try_fork:
    ; Free stat frame first
    add rsp, 288

    test qword [config_flags], (1 << CFG_GIT_STATUS_FORK)
    jz .cgd_use_cache2

    ; Check if 5 seconds have passed since last fork
    sub rsp, 16
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    mov rsi, rsp
    syscall
    mov rax, [rsp]
    add rsp, 16
    mov rbx, [git_status_cache_time]
    sub rax, rbx
    cmp rax, 5
    jl .cgd_use_cache2

    ; Time to re-check: fork "git status --porcelain"
    sub rsp, 16
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    mov rsi, rsp
    syscall
    mov rax, [rsp]
    mov [git_status_cache_time], rax
    add rsp, 16

    ; Create pipe
    mov rax, SYS_PIPE
    lea rdi, [pipe_fds]
    syscall
    test rax, rax
    jnz .cgd_use_cache2

    mov rax, SYS_FORK
    syscall
    test rax, rax
    jz .cgd_child
    js .cgd_use_cache2

    ; Parent: close write end, read 1 byte
    mov rbx, rax
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall

    sub rsp, 16
.cgd_read:
    mov rax, SYS_READ
    mov edi, [pipe_fds]
    mov rsi, rsp
    mov rdx, 1
    syscall
    cmp rax, -4               ; EINTR: a cut read here reads as a clean
    je .cgd_read              ; tree, and the prompt loses its mark
    mov r12, rax              ; bytes read
    add rsp, 16

    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall

    ; Wait for child
    sub rsp, 16
    mov rdi, rbx
    lea rsi, [rsp]
    xor edx, edx
    xor r10d, r10d
    call wait4_retry
    add rsp, 16

    ; Cache result
    test r12, r12
    jz .cgd_fork_clean
    mov byte [git_status_cached], 1
    mov eax, 1
    pop r12
    pop rbx
    ret
.cgd_fork_clean:
    mov byte [git_status_cached], 0
    xor eax, eax
    pop r12
    pop rbx
    ret

.cgd_use_cache2:
    cmp byte [git_status_cached], 0
    jne .cgd_dirty2
    xor eax, eax
    pop r12
    pop rbx
    ret
.cgd_dirty2:
    mov eax, 1
    pop r12
    pop rbx
    ret

.cgd_child:
    ; cd to git root so git status works from subdirectories
    mov rax, SYS_CHDIR
    lea rdi, [git_root_buf]
    syscall
    ; Redirect stdout to pipe write end
    mov rax, SYS_DUP2
    mov edi, [pipe_fds + 4]
    mov esi, 1
    syscall
    ; Redirect stderr to /dev/null
    mov rax, SYS_OPEN
    lea rdi, [.cgd_devnull]
    mov rsi, O_WRONLY
    xor edx, edx
    syscall
    mov edi, eax
    mov rax, SYS_DUP2
    mov esi, 2
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds]
    syscall
    mov rax, SYS_CLOSE
    mov edi, [pipe_fds + 4]
    syscall
    ; exec git status --porcelain
    sub rsp, 40
    lea rax, [.cgd_git]
    mov [rsp], rax
    lea rax, [.cgd_status]
    mov [rsp + 8], rax
    lea rax, [.cgd_porcelain]
    mov [rsp + 16], rax
    mov qword [rsp + 24], 0
    mov rax, SYS_EXECVE
    lea rdi, [.cgd_git]
    mov rsi, rsp
    lea rdx, [env_array]
    syscall
    mov rax, SYS_EXIT
    xor edi, edi
    syscall

.cgd_use_cache:
    cmp byte [git_status_cached], 0
    jne .cgd_dirty

.cgd_clean:
    xor eax, eax
    add rsp, 288
    pop r12
    pop rbx
    ret

.cgd_dirty:
    mov eax, 1
    add rsp, 288
    pop r12
    pop rbx
    ret

.cgd_index: db "/.git/index", 0
.cgd_refs_prefix: db "/.git/refs/heads/", 0
.cgd_git: db "/usr/bin/git", 0
.cgd_status: db "status", 0
.cgd_porcelain: db "--porcelain", 0
.cgd_devnull: db "/dev/null", 0

; ══════════════════════════════════════════════════════════════════════
; Check ~/.pointer/lastdir after command execution
; If file was modified within last 2 seconds, cd to its content
; ══════════════════════════════════════════════════════════════════════
check_lastdir:
    push rbx
    push r12

    ; Build path: $HOME/.pointer/lastdir
    mov rdi, [envp]
    call find_env_home
    test rax, rax
    jz .cld_done

    lea rdi, [path_buf]
    mov rsi, rax
    call strcpy_rsi_rdi
    lea rdi, [path_buf + rax]
    lea rsi, [.cld_suffix]
    call strcpy_rsi_rdi

    ; Stat the file
    sub rsp, 144
    mov rax, SYS_STAT
    lea rdi, [path_buf]
    mov rsi, rsp
    syscall
    test rax, rax
    js .cld_no_file

    ; Check mtime: compare with current time
    mov r12, [rsp + 88]       ; st_mtim.tv_sec
    add rsp, 144

    ; Get current time
    sub rsp, 16
    mov rax, SYS_CLOCK_GETTIME
    mov rdi, CLOCK_MONOTONIC
    lea rsi, [rsp]
    syscall
    ; Use realtime clock instead for file mtime comparison
    mov rax, 228              ; SYS_CLOCK_GETTIME
    xor edi, edi              ; CLOCK_REALTIME = 0
    lea rsi, [rsp]
    syscall
    mov rbx, [rsp]            ; current time
    add rsp, 16

    ; Age = current - mtime
    sub rbx, r12
    cmp rbx, 2
    jg .cld_done              ; older than 2 seconds, skip

    ; Read the file content
    mov rax, SYS_OPEN
    lea rdi, [path_buf]
    xor esi, esi              ; O_RDONLY
    xor edx, edx
    syscall
    test rax, rax
    js .cld_done
    mov rbx, rax              ; fd

    mov rax, SYS_READ
    mov rdi, rbx
    lea rsi, [suggestion_buf]
    mov rdx, 4095
    syscall
    push rax
    mov rax, SYS_CLOSE
    mov rdi, rbx
    syscall
    pop rax
    test rax, rax
    jle .cld_done

    ; Null-terminate and strip trailing newline
    mov byte [suggestion_buf + rax], 0
    dec rax
    cmp byte [suggestion_buf + rax], 10
    jne .cld_no_strip
    mov byte [suggestion_buf + rax], 0
.cld_no_strip:

    ; cd to the directory
    lea rdi, [suggestion_buf]
    call chdir_logical
    test rax, rax
    js .cld_done
    call cwd_changed
    call add_dir_history
    jmp .cld_done

.cld_no_file:
    add rsp, 144
.cld_done:
    pop r12
    pop rbx
    ret

.cld_suffix: db "/.pointer/lastdir", 0

; ══════════════════════════════════════════════════════════════════════
; Tab complete colon commands (:th -> :theme, etc.)
; rdi = word starting with ':'
; ══════════════════════════════════════════════════════════════════════
tab_complete_colon:
    push rbx
    push r12
    push r13

    mov r12, rdi             ; prefix (":th" etc.)
    call strlen
    mov r13, rax             ; prefix length

    mov qword [tab_count], 0
    mov qword [tab_buf_pos], 0

    ; Scan colon_dispatch_table
    lea rbx, [colon_dispatch_table]
.tcc_loop:
    mov rsi, [rbx]           ; string pointer
    test rsi, rsi
    jz .tcc_done             ; sentinel

    ; Compare prefix against this command name
    xor ecx, ecx
.tcc_cmp:
    cmp rcx, r13
    jge .tcc_match           ; prefix fully matched
    movzx eax, byte [r12 + rcx]
    cmp al, [rsi + rcx]
    jne .tcc_next
    inc rcx
    jmp .tcc_cmp

.tcc_match:
    cmp qword [tab_count], MAX_TAB_RESULTS - 1
    jge .tcc_next
    ; Copy command name to tab_buf
    mov rax, [tab_buf_pos]
    lea rdi, [tab_buf + rax]
    mov rcx, [tab_count]
    mov [tab_results + rcx*8], rdi
    push rsi
    call strcpy_rsi_rdi
    pop rsi
    inc rax                  ; past null
    add [tab_buf_pos], rax
    inc qword [tab_count]

.tcc_next:
    add rbx, 16              ; next entry (2 qwords: string + handler)
    jmp .tcc_loop

.tcc_done:
    pop r13
    pop r12
    pop rbx
    ret
