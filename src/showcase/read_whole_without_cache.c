#include <unistd.h>
#include <fcntl.h>

#define N 100
#define SIZE 1024 * 1024

int main(int argc, const char *argv[]) {
    if (argc != 2) {
        return 1;
    }
    int fd = open(argv[1], O_RDONLY);
    char data[SIZE];

    for (int i = 0; i < N; i++) {
        lseek(fd, 0, SEEK_SET);
        read(fd, data, SIZE);
    }

    close(fd);

    return 0;
}
