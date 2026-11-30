.intel_syntax noprefix
.global main

.extern tcgetattr
.extern tcsetattr
.extern printf
.extern fflush
.extern usleep
.extern rand
.extern srandom
.extern time

.set ICANON, 0x002
.set ECHO, 0x008
.set TCSANOW, 0
.set O_NONBLOCK, 0x800
.set F_SETFL, 0x004

.set HEIGHT, 24
.set WIDTH, 80

.set PLAYERW, 5
.set PLAYERH, 3
.set PIPEW, 12
.set PIPEGAP, PLAYERH + 4

.set COLOR_NONE, 0
.set COLOR_GREEN, 1
.set COLOR_YELLOW, 2
.set COLOR_COUNT, 3

.section .bss
oldt: .zero 64
newt: .zero 64
sbuf: .zero HEIGHT * WIDTH
cbuf: .zero HEIGHT * WIDTH
ibuf: .zero 1
initialized: .zero 1

playerx: .zero 8
playery: .zero 8
pipex: .zero 8
pipey: .zero 8
increased_score: .zero 1

game_over: .zero 1

aabb1: .zero 32 # x y w h
aabb2: .zero 32 # x y w h

score: .zero 8
high_score: .zero 8
fallf: .zero 8 # fall frame counter

.section .data
green_color: .asciz "\033[32m"
yellow_color: .asciz, "\033[33m"
reset_color: .asciz "\033[0m"
clean_screen: .asciz "\033[2J"
show_cursor: .asciz "\033[?25h"
hide_cursor: .asciz "\033[?25l"
cursor_to_home: .asciz "\033[H"
set_cursor: .asciz "\033[%i:%if"
ui_str:         .asciz "score: %u, high score: %u\nk - jump\nq - quit\n"
game_over_str: .asciz "Game Over!                \nscore: %u, high score: %u\nr - restart\nq - quit\n"

.section .text
main:
    call init

    main_loop:
        cmp byte ptr [game_over], 1
        je game_over_loop

        call getkey
        cmp al, 'q'
        je main_end

        call update_player
        call update_pipes

        call clear_sbuf
        call clear_cbuf
        call draw_pipes
        call draw_player
        call render_sbuf
        call draw_ui

        mov rdi, 1000000 / 60
        call usleep
        jmp main_loop

    game_over_loop:
        call getkey
        cmp al, 'q'
        je main_end
        cmp al, 'r'
        je main

        call clear_sbuf
        call draw_pipes
        call draw_player
        call render_sbuf
        call draw_ui

        jmp game_over_loop

    main_end:
        call cleanup
        mov eax, 0
        ret

# Game Logic
update_player:
    cmp al, 'k'
    je jump

    mov rax, qword ptr [playerx]
    mov qword ptr [aabb1 + 0], rax
    mov rax, qword ptr [playery]
    mov qword ptr [aabb1 + 8], rax
    mov qword ptr [aabb1 + 16], PLAYERW
    mov qword ptr [aabb1 + 24], PLAYERH

    # Check if it's touching a pipe

    # Top pipe
    mov rax, qword ptr [pipex]
    mov qword ptr [aabb2 + 0], rax
    mov qword ptr [aabb2 + 8], 0
    mov qword ptr [aabb2 + 16], PIPEW
    mov rax, qword ptr [pipey]
    mov qword ptr [aabb2 + 24], rax
    call check_aabb
    cmp al, 0
    jne end_game

    # Bottom pipe
    mov rax, qword ptr [pipex]
    mov qword ptr [aabb2 + 0], rax
    mov rax, qword ptr [pipey]
    mov qword ptr [aabb2 + 8], rax
    add qword ptr [aabb2 + 8], PIPEGAP
    mov qword ptr [aabb2 + 16], PIPEW
    mov qword ptr [aabb2 + 24], HEIGHT
    mov rax, [pipey]
    sub qword ptr [aabb2 + 24], rax
    call check_aabb
    cmp al, 0
    jne end_game

    # Check if the score should be increased
    mov rax, qword ptr [pipex]
    mov qword ptr [aabb2 + 0], rax
    mov rax, qword ptr [pipey]
    mov qword ptr [aabb2 + 8], rax
    mov qword ptr [aabb2 + 16], PIPEW
    mov qword ptr [aabb2 + 24], PIPEGAP

    call check_aabb
    cmp al, 0
    jg inc_score

    mov byte ptr [increased_score], 0

    check_fall:
        inc qword ptr [fallf]
        cmp qword ptr [fallf], 5 # fall every 5 frames
        je fall
        jmp update_player_end

    jump:
        sub qword ptr [playery], 4
        jmp update_player_end

    inc_score:
        cmp byte ptr [increased_score], 1
        je check_fall
        mov byte ptr [increased_score], 1
        inc qword ptr [score]

        mov rax, qword ptr [score]
        cmp qword ptr [high_score], rax
        jge update_player_end

        mov qword ptr [high_score], rax

        jmp update_player_end

    fall:
        mov qword ptr [fallf], 0
        inc qword ptr [playery]
        cmp qword ptr [playery], HEIGHT
        jge end_game
        cmp qword ptr [playery], 0
        jl end_game
        jmp update_player_end

    end_game:
        mov byte ptr [game_over], 1

    update_player_end:
        ret

update_pipes:
    dec qword ptr [pipex]
    cmp qword ptr [pipex], 0 - PIPEW + 1 # outside of screen
    jne update_pipes_end
    call reset_pipes

    update_pipes_end:
        ret

reset_pipes:
    mov qword ptr [pipex], WIDTH + PIPEW

    # Random number in range [5, HEIGHT - 8]
    call rand
    mov rcx, HEIGHT - 8
    sub rcx, 5
    inc rcx
    xor rdx, rdx
    div rcx
    add rdx, 5

    mov qword ptr [pipey], rdx

    ret

# Util
# Gets key presses using read, sets them into ibuf and returns it thorugh eax
getkey:
    mov rdi, 0
    lea rsi, [ibuf]
    mov rdx, 1
    call read

    cmp rax, 1
    jne getkey_no_key

    movzx eax, byte ptr [ibuf]
    ret

    getkey_no_key:
        xor eax, eax
        ret

# Checks collision between aabb1 and aabb2
check_aabb:
    mov rax, [aabb1 + 0]
    add rax, [aabb1 + 16]
    cmp rax, [aabb2 + 0]
    jle aabb_false

    mov rax, [aabb2 + 0]
    add rax, [aabb2 + 16]
    cmp rax, [aabb1 + 0]
    jle aabb_false

    mov rax, [aabb1 + 8]
    add rax, [aabb1 + 24]
    cmp rax, [aabb2 + 8]
    jle aabb_false

    mov rax, [aabb2 + 8]
    add rax, [aabb2 + 24]
    cmp rax, [aabb1 + 8]
    jle aabb_false

    mov al, 1
    ret

    aabb_false:
        xor al, al
        ret

# Rendering
draw_ui:
    lea rdi, [ui_str]
    cmp byte ptr [game_over], 1
    jne draw_ui_print
    lea rdi, [game_over_str]

    draw_ui_print:
        mov rsi, [score]
        mov rdx, [high_score]
        call printf

    ret

draw_player:
    mov rdi, [playerx]
    mov rsi, [playery]
    mov rdx, PLAYERW
    mov rcx, PLAYERH
    mov r8, 'X'
    mov r9, COLOR_YELLOW
    call draw_rect
    ret

draw_pipes:
    # Top pipe
    mov rdi, [pipex]
    mov rsi, 0
    mov rdx, PIPEW
    mov rcx, [pipey]
    mov r8, '0'
    mov r9, COLOR_GREEN
    call draw_rect

    # Bottom pipe
    mov rdi, [pipex]
    mov rsi, [pipey]
    add rsi, PIPEGAP
    mov rdx, PIPEW
    mov rcx, HEIGHT
    sub rcx, [pipey]
    mov r8, '0'
    mov r9, COLOR_GREEN
    call draw_rect

    ret

# rdi - x, rsi - y, rdx - width, rcx - height, r8 - char, r9 - color
draw_rect:
    mov r10, rdx # width
    mov r11, rcx # height
    mov r14, rdi # initial x
    mov r15, rsi # initial y

    mov r13, 0 # y offset
    draw_rect_height_loop:
        cmp r13, r11
        jge draw_rect_end

        mov r12, 0 # x offset
        draw_rect_width_loop:
            cmp r12, r10
            jge draw_rect_next_row

            mov rdi, r14
            add rdi, r12
            mov rsi, r15
            add rsi, r13
            mov rdx, r8
            mov rcx, r9
            call draw_at

            inc r12
            jmp draw_rect_width_loop

        draw_rect_next_row:
            inc r13
            jmp draw_rect_height_loop

    draw_rect_end:
        ret

# rdi - x, rsi - y, rdx - char, rcx - color
draw_at:
    push rbx
    cmp rdi, 0
    jl draw_at_end
    cmp rdi, WIDTH
    jge draw_at_end
    cmp rsi, 0
    jl draw_at_end
    cmp rsi, HEIGHT
    jge draw_at_end
    cmp rcx, 0
    jl draw_at_end
    cmp rcx, COLOR_COUNT
    jge draw_at_end

    mov rbx, rsi
    imul rbx, WIDTH
    add rbx, rdi
    mov byte ptr [sbuf + rbx], dl
    mov byte ptr [cbuf + rbx], cl

    draw_at_end:
        pop rbx
        ret

render_sbuf:
    xor r12, r12 # index
    xor r13, r13 # row
    xor r14, r14 # col

    lea rdi, [cursor_to_home]
    call printf

    render_sbuf_loop:
        cmp r12, HEIGHT*WIDTH
        jge render_sbuf_end

        movzx r15, byte ptr [cbuf + r12]

        cmp r15, COLOR_GREEN
        je render_sbuf_loop_green

        cmp r15, COLOR_YELLOW
        je render_sbuf_loop_yellow

        jmp render_sbuf_loop_char

        render_sbuf_loop_green:
            lea rdi, [green_color]
            call printf
            jmp render_sbuf_loop_char

        render_sbuf_loop_yellow:
            lea rdi, [yellow_color]
            call printf
            jmp render_sbuf_loop_char

        render_sbuf_loop_char:
            mov rdi, [sbuf + r12]
            call putchar

        lea rdi, [reset_color]
        call printf

        inc r12
        inc r14

        cmp r14, WIDTH
        jl render_sbuf_next
        inc r13
        xor r14, r14
        lea rdi, [set_cursor]
        mov rsi, r13
        inc rsi
        mov rdx, r14
        inc rdx
        call printf

        xor rdi, rdi
        call fflush

        render_sbuf_next:
            jmp render_sbuf_loop

    render_sbuf_end:
        ret

clear_sbuf:
    mov al, '.'
    lea rdi, [sbuf]
    mov ecx, HEIGHT * WIDTH
    rep stosb
    ret

clear_cbuf:
    mov al, COLOR_NONE
    lea rdi, [cbuf]
    mov ecx, HEIGHT * WIDTH
    rep stosb
    ret

init:
    lea rdi, [hide_cursor]
    call printf
    xor rdi, rdi
    call fflush

    lea rdi, [cursor_to_home]
    call printf

    lea rdi, [clean_screen]
    call printf

    mov al, byte ptr [initialized]
    test al, al
    jnz init_set_vars

    # Enable raw mode
    mov rdi, 0
    lea rsi, [oldt]
    call tcgetattr

    lea rsi, [oldt]
    lea rdi, [newt]
    mov rcx, 64
    rep movsb

    and word ptr [newt + 3 * 4], ~(ICANON | ECHO)

    mov rdi, 0
    mov rsi, TCSANOW
    lea rdx, [newt]
    call tcsetattr

    # Make stdin non blocking
    mov rdi, 0
    mov rsi, F_SETFL
    mov rdx, O_NONBLOCK
    call fcntl

    mov rdi, [stdout]   # FILE*
    xor rsi, rsi        # buf = NULL
    mov rdx, 2          # _IONBF
    xor rcx, rcx        # size = 0
    call setvbuf

    # Seed random
    xor edi, edi
    call time
    mov rdi, rax
    call srandom

    init_set_vars:
        mov qword ptr [playerx], 10
        mov qword ptr [playery], 10
        mov qword ptr [fallf], 0
        mov qword ptr [score], 0
        call reset_pipes

        mov byte ptr [game_over], 0
        mov byte ptr [initialized], 1

    ret

cleanup:
    lea rdi, [show_cursor]
    call printf
    xor rdi, rdi
    call fflush

    # Disable raw mode
    mov rdi, 0
    mov rsi, TCSANOW
    lea rdx, [oldt]
    call tcsetattr

    ret
