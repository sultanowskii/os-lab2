#include <stddef.h>
#include <sys/types.h>

#define N 100
#define SIZE 1024 * 1024

int lab2_open(const char *s);
int lab2_read(int handle, char *buf, size_t count);
int lab2_lseek(int handle, off_t offset);
int lab2_close(int handle);

int main(int argc, const char *argv[]) {
    if (argc != 2) {
        return 1;
    }
    int handle = lab2_open(argv[1]);
    char data[SIZE];

    for (int i = 0; i < N; i++) {
        lab2_lseek(handle, 0);
        lab2_read(handle, data, SIZE);
    }

    lab2_close(handle);

    return 0;
}
