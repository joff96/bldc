CFLAGS = -O2 -g -Wall -Wextra -Wundef -Wshadow -std=gnu99 -I../../motor

test: main.c ../../motor/hall_speed.c ../../motor/hall_speed.h
	gcc $(CFLAGS) main.c ../../motor/hall_speed.c -o $@ -lm

run: test
	./test

clean:
	rm -f test
