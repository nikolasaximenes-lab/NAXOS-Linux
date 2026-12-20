@echo off
rem build.bat - equivalente ao Makefile do NAXOS OS, para Windows (sem precisar do make).
rem Uso:  build.bat                 -> gera build\naxos.img (modo texto)
rem       build.bat rodar           -> gera e abre no QEMU
rem       build.bat rodar grafico   -> o mesmo, mas liga o video grafico (VBE, 32 bits)

rem ---- Acha o NASM: primeiro no PATH, depois na pasta de instalacao padrao.
set "NASM=nasm"
where nasm >nul 2>nul
if errorlevel 1 (
    if exist "C:\Program Files\NASM\nasm.exe" (
        set "NASM=C:\Program Files\NASM\nasm.exe"
    ) else (
        echo ERRO: NASM nao encontrado. Instale em https://www.nasm.us
        exit /b 1
    )
)

rem ---- Acha o GCC: no PATH, ou em C:\mingw32\bin ou C:\mingw64\bin.
where gcc >nul 2>nul
if not errorlevel 1 goto gcc_ok
if exist "C:\mingw32\bin\gcc.exe" set "PATH=C:\mingw32\bin;%PATH%"
if exist "C:\mingw64\bin\gcc.exe" set "PATH=C:\mingw64\bin;%PATH%"
where gcc >nul 2>nul
if errorlevel 1 (
    echo ERRO: GCC nao encontrado. Extraia o WinLibs em C:\mingw32 ^(a pasta bin fica dentro^).
    exit /b 1
)
:gcc_ok

if not exist build mkdir build

set "NASMFLAGS="
if /i "%1"=="grafico" set "NASMFLAGS=-dMODO_GRAFICO"
if /i "%2"=="grafico" set "NASMFLAGS=-dMODO_GRAFICO"

echo [1/5] Estagio 1 e 2 do boot
"%NASM%" -f bin boot\mbr.asm -o build\mbr.bin
if errorlevel 1 exit /b 1
"%NASM%" %NASMFLAGS% -f bin boot\estagio2.asm -o build\estagio2.bin
if errorlevel 1 exit /b 1

echo [2/5] Assembly do kernel
setlocal enabledelayedexpansion
"!NASM!" -f win32 kernel\entrada.asm -o build\entrada.o
if errorlevel 1 exit /b 1
set "OBJS=build\entrada.o"
for %%f in (kernel\*.asm) do (
    if /i not "%%~nf"=="entrada" (
        echo       %%f
        "!NASM!" -f win32 %%f -o build\%%~nf_asm.o
        if errorlevel 1 exit /b 1
        set "OBJS=!OBJS! build\%%~nf_asm.o"
    )
)

echo [3/5] Kernel em C
for %%f in (kernel\*.c) do (
    echo       %%f
    gcc -m32 -ffreestanding -fno-pic -fno-stack-protector -fno-asynchronous-unwind-tables -fno-tree-loop-distribute-patterns -O1 -Wall -Wextra -c %%f -o build\%%~nf.o
    if errorlevel 1 exit /b 1
    set "OBJS=!OBJS! build\%%~nf.o"
)

echo [4/5] Linkando o kernel em 0x10000
ld -m i386pe -Ttext 0x10000 --oformat binary -o build\kernel.bin !OBJS!
if errorlevel 1 exit /b 1

echo [5/5] Montando a imagem de disco
rem Imagem de 1,44 MB: setor 0 = estagio 1, setor 1 = estagio 2, setor 9 (byte 4608) = kernel.
powershell -NoProfile -Command "$a=[IO.File]::ReadAllBytes('build\mbr.bin'); $c=[IO.File]::ReadAllBytes('build\estagio2.bin'); $k=[IO.File]::ReadAllBytes('build\kernel.bin'); if($k.Length -gt 102400){throw 'ERRO: kernel maior que 100 KB'}; $i=New-Object byte[] 1474560; [Array]::Copy($a,0,$i,0,$a.Length); [Array]::Copy($c,0,$i,512,$c.Length); [Array]::Copy($k,0,$i,4608,$k.Length); [IO.File]::WriteAllBytes('build\naxos.img',$i)"
if errorlevel 1 exit /b 1
echo Imagem gerada: build\naxos.img

if /i not "%1"=="rodar" exit /b 0

where qemu-system-i386 >nul 2>nul
if %errorlevel%==0 (
    qemu-system-i386 -drive format=raw,file=build\naxos.img
    exit /b 0
)
if exist "C:\Program Files\qemu\qemu-system-i386.exe" (
    "C:\Program Files\qemu\qemu-system-i386.exe" -drive format=raw,file=build\naxos.img
    exit /b 0
)
echo ERRO: QEMU nao encontrado. Instale em https://www.qemu.org/download/#windows
exit /b 1
