This is a flappy bird clone running in the terminal and entirely written in x86-64 assembly. (Only works on linux)

## Building
There is a Makefile available, however, you can build it with these commands:

```sh
as -o main.o main.s
gcc -g -no-pie -o flappy-asm main.o
```
