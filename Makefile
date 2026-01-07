all:
	as -o main.o main.s
	gcc -g -no-pie -o flappy-asm main.o

clean:
	rm main.o flappy-asm
