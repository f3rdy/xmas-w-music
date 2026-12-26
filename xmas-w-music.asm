; xmas-w-music.asm — tiny x86-64 Linux ELF with a chiptune, FASM
; fasm xmas-w-music.asm xmas-w-music && chmod +x xmas-w-music && ./xmas-w-music
;
; Original tree: Víctor Duarte Melo
; Tune: "Shchedryk" / "Carol of the Bells", Mykola Leontovych (public domain).
; The whole song is synthesized into a memfd, a child plays it with aplay and
; the parent blinks the tree in time. Without aplay the tree blinks silently.
; The motif has four notes, the tree four kinds of ornaments: each note lights
; its own kind, the star marks the downbeat, the last bar lights everything.
format binary
use64
org 0x400000

TICK  = 1280                    ; samples per eighth note = 160 ms at 8 kHz
BARS  = bars_end-bars
TICKS = BARS*6
SONG  = TICKS*TICK
ECHO  = TICK*3/2                ; dotted-eighth echo

image:
    db 0x7f,'ELF',2,1,1,0,0,0,0,0,0,0,0,0
    dw 2,0x3e
    dd 1
    dq start,program-image,0
    dd 0
    dw 64,56
program:                        ; overlaps the ELF header: phnum = 1
    dd 1,5
    dq 0,image,image,finish-image,finish-image,0x1000

start:
    pop rax                     ; argc
    lea r15,[rsp+rax*8+8]       ; envp: aplay needs PATH and XDG_RUNTIME_DIR
    sub rsp,SONG+4096
    push rsp
    pop rdi
    mov ecx,4096                ; silence for the echo to start from
    mov al,128
    rep stosb
    mov esi,bars

; --- synthesizer: unsigned 8 bit, 8 kHz, mono = the aplay defaults ----------
; r8 lead phase  r9 lead step  r10 lead envelope  r11 bass phase
; r12 bass step  r13 noise     rsi mix            rbx bass note  rbp pattern
bar:
    xor eax,eax
    lodsb
    mov ebx,eax
    and ebx,15
    shr eax,4
    imul eax,eax,6
    lea ebp,[rax+patterns]
    push rsi
    push 6
tick:
    movzx ecx,byte [rbp]
    inc ebp
    jrcxz hold                  ; 0 = let the note ring
    call pitch
    mov r9d,eax
    mov r10d,40 shl 16
hold:
    xor eax,eax
    mov ecx,ebx
    jrcxz rest                  ; 0 = no bass, no bells
    call pitch
    mov ecx,ebp                 ; bass hops an octave every eighth
    and cl,1
    inc ecx
    shr eax,cl
rest:
    mov r12d,eax
    mov ecx,TICK
sample:
    mov eax,r10d                ; bell-like exponential decay
    shr eax,11
    sub r10d,eax
    add r8d,r9d
    mov eax,r8d
    cdq                         ; sign of the phase = square wave
    mov eax,r10d
    shr eax,16
    xor eax,edx
    mov esi,eax
    test r12d,r12d
    jz mix
    add r11d,r12d
    mov eax,r11d
    cdq
    mov eax,ecx                 ; bass fades within each eighth
    shr eax,6
    xor eax,edx
    add esi,eax
    cmp ch,4                    ; sleigh bells: 32 ms noise burst
    jb mix
    imul r13d,r13d,69069
    inc r13d
    mov eax,r13d
    sar eax,28
    add esi,eax
mix:
    movzx eax,byte [rdi-ECHO]
    shr eax,1
    lea eax,[rsi+rax+64]        ; mix + (echo-128)/2 + 128
    stosb
    loop sample
    dec dword [rsp]
    jnz tick
    pop rax
    pop rsi
    cmp esi,bars_end
    jne bar

; --- hand the song to aplay -------------------------------------------------
    mov edi,aplay               ; memfd_create(any name, 0)
    xor esi,esi
    mov eax,319
    syscall
    mov ebx,eax
    mov edi,eax                 ; pwrite64 keeps the file offset at 0
    lea rsi,[rsp+4096]
    mov edx,SONG
    xor r10d,r10d
    mov al,18
    syscall
    push 57                     ; fork
    pop rax
    syscall
    test eax,eax
    jnz parent
    push 1                      ; prctl(PR_SET_PDEATHSIG, SIGTERM)
    pop rdi
    push 15
    pop rsi
    mov eax,157
    syscall
    mov edi,ebx                 ; stdin = song
    xor esi,esi
    mov al,33
    syscall
    push 2                      ; stderr = memfd too, keeps the tree clean
    pop rsi
    mov al,33
    syscall
    push 0
    push options
    push aplay
    push env
    push rsp
    pop rsi
    mov edi,[rsi]
    mov rdx,r15
    push 59                     ; execve
    pop rax
    syscall
    jmp exit

; --- tree -------------------------------------------------------------------
parent:
    lea r14,[rsp+4096]          ; frame buffer, reuses the song memory
    push 160000000              ; timespec: one eighth note
    push 0
    push 5
    pop r12                     ; first frame skips the cursor-up prefix
    mov ebp,TICKS               ; counts down
frame:
    mov rdi,r14
    mov eax,0x30325b1b          ; ESC [ 20 A
    stosd
    mov al,'A'
    stosb
    mov eax,ebp
    push 6
    pop rcx
    cdq
    div ecx
    movzx ebx,byte [lights+rdx]
    cmp ebp,6
    ja dark
    mov bl,111101b              ; finale: everything but the needles
dark:
    mov esi,tree
    push 12
    pop rdx
row:
    mov ecx,edx
    mov al,32
    rep stosb
    imul ecx,edx,-2
    add ecx,25
character:
    lodsb
    and eax,7
    bt ebx,eax
    push rsi
    lea esi,[cells+rax*4]
    mov eax,0x3b305b1b          ; ESC [ 0 ;
    jnc unlit
    mov eax,0x3b375b1b          ; ESC [ 7 ; = reverse video, the bulb is on
unlit:
    stosd
    movsd
    pop rsi
    loop character
    mov eax,0x6d305b1b          ; ESC [ 0 m
    stosd
    mov al,10
    stosb
    dec edx
    jnz row
print:                          ; the footer follows the tree, runs are packed
    lodsb
    push 1
    pop rcx
    test al,al
    jns literal
    and eax,127
    xchg eax,ecx
    lodsb
literal:
    rep stosb
    cmp esi,footer_end
    jne print
    lea rsi,[r14+r12]
    xor r12d,r12d
    sub rdi,rsi
    push rdi
    pop rdx
    push 1                      ; write
    pop rax
    mov edi,eax
    syscall
    push rsp                    ; nanosleep
    pop rdi
    xor esi,esi
    push 35
    pop rax
    syscall
    dec ebp
    jnz frame
    or rdi,-1                   ; wait4: let the last echo ring out
    xor edx,edx                 ; r10 is still 0
    push 61
    pop rax
    syscall
exit:
    push 60
    pop rax
    xor edi,edi
    syscall

; ecx = semitones above C#4 -> eax = 32 bit phase step, clobbers rcx
pitch:
    mov eax,148810883           ; 277.18 Hz * 2^32 / 8000
@@: imul rax,rax,69433          ; 2^(1/12) * 65536
    shr rax,16
    loop @b
    ret

; --- data -------------------------------------------------------------------
env     db '/usr/bin/env',0
aplay   db 'aplay',0
options db '-q',0
lights  db 000101b,100000b,100000b,010000b,001000b,000100b  ; bit = tree digit, time runs backwards
cells   db '31m*32m^36m&31m+33mo35m@'

D4=1
E4=3
Fis=5
G4=6
A4=8
Bb=9
C5=11
D5=13
Eb=14
F5=16
G5=18
times ($ and 1) db 0            ; even address: its parity picks the bass octave
patterns:
    db Bb,0,A4,Bb,G4,0          ; 0 the motif
    db D5,0,C5,D5,Bb,0          ; 1 a third up
    db G5,0,G5,G5,F5,Eb         ; 2
    db D5,0,D5,D5,C5,Bb         ; 3
    db C5,0,C5,C5,D5,C5         ; 4
    db G4,0,G4,G4,G4,0          ; 5
    db D4,E4,Fis,G4,A4,Bb        ; 6 the run
    db C5,D5,C5,0,Bb,0          ; 7
    db D5,0,C5,D5,G4,0          ; 8 last words
    db G4,0,0,0,0,0             ; 9
bars:                           ; pattern, bass (0 = rest)
    db 0x00,0x00,0x00,0x00
    db 0x06,0x04,0x02,0x01      ; G F Eb D
    db 0x0E,0x09,0x0B,0x06      ; Eb Bb C G
    db 0x16,0x16,0x16,0x16
    db 0x26,0x36,0x4B,0x56
    db 0x61,0x71,0x61,0x71
    db 0x04,0x02,0x01,0x0B
    db 0x06,0x06,0x80,0x96
bars_end:

tree:
    db '0'
    db '111'
    db '12111'
    db '1111111'
    db '111111311'
    db '11211111111'
    db '1111111111111'
    db '111141111111121'
    db '21111113111111411'
    db '1221111411143111131'
    db '111111123153111111315'
    db '11153111111111511112112'
RUN=128                         ; RUN+n,c = n times c
footer:
    db 27,'[34m',RUN+25,'#',27,'[35m',10
    db RUN+12,' II',10,RUN+12,' II',10
    db RUN+25,'~',27,'[31m',10
    db RUN+5,' MERRY CHRISTMAS',10,RUN+11,' AND',10
    db RUN+4,' HAPPY HOLIDAYS !',10,RUN+25,'~',27,'[0m',10
footer_end:
finish:
