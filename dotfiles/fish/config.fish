# Pilih GIF pixel-art secara acak untuk fastfetch di Kitty
    set -l gif_dir "$XDG_CONFIG_HOME/fastfetch/gifs"
    set -l spacer_file "$XDG_CONFIG_HOME/fastfetch/spacer.txt"
    set -l gifs $gif_dir/*.gif
    set -g fish_greeting

    if test "$TERM" = "xterm-kitty"; and count $gifs > /dev/null
        mkdir -p (dirname "$spacer_file")
        # Area kotak terkunci: 24 kolom x 10 baris (persis setinggi 10 baris info fastfetch)
        printf '%24s\n' "" "" "" "" "" "" "" "" "" "" > "$spacer_file"

        set -l chosen_gif (printf "%s\n" $gifs | shuf -n 1)

        fastfetch \
            --logo "$spacer_file" \
            --logo-padding-top 0 \
            --logo-padding-left 2 \
            --logo-padding-right 2

        # Kunci posisi vertikal otomatis tepat sejajar dengan baris OS
        set -l cur_row (bash -c 'printf "\e[6n" > /dev/tty; IFS=";" read -rsdR row col < /dev/tty; echo "${row#*[}"')
        set -l top_row 0
        if test -n "$cur_row"; and test "$cur_row" -ge 12
            set top_row (math "$cur_row - 12")
        end

        printf '\e[s'
        kitten icat --stdin=no --align=center --place="24x10@2x$top_row" "$chosen_gif"
        printf '\e[u'
        echo ""
    else
        fastfetch
    end
