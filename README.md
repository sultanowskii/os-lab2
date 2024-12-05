# Лабораторная работа №2

Вариант: `Linux`, `Clock`

ФИО: `Султанов Артур Радикович`

Группа: `P3313`

Преподаватель: `Смирнов Виктор Игоревич`

## Текст задания

Для оптимизации работы с блочными устройствами в ОС существует кэш страниц с данными, которыми мы производим операции чтения и записи на диск. Такой кэш позволяет избежать высоких задержек при повторном доступе к данным, так как операция будет выполнена с данными в RAM, а не на диске (вспомним пирамиду памяти).

В данной лабораторной работе необходимо реализовать блочный кэш в пространстве пользователя в виде динамической библиотеки (dll или so). Политику вытеснения страниц и другие элементы задания необходимо получить у преподавателя.

При выполнении работы необходимо реализовать простой API для работы с файлами, предоставляющий пользователю следующие возможности:

1. Открытие файла по заданному пути файла, доступного для чтения. Процедура возвращает некоторый хэндл на файл. Пример:

    ```c
    int lab2_open(const char *path)
    ```

2. Закрытие файла по хэндлу. Пример:

    ```c
    int lab2_close(int fd)
    ```

3. Чтение данных из файла. Пример:

    ```c
    ssize_t lab2_read(int fd, void buf[.count], size_t count)
    ```

4. Запись данных в файл. Пример:

    ```c
    ssize_t lab2_write(int fd, const void buf[.count], size_t count)
    ```

5. Перестановка позиции указателя на данные файла. Достаточно поддержать только абсолютные координаты. Пример:

    ```c
    ​​​​​​​off_t lab2_lseek(int fd, off_t offset, int whence)
    ```

6. Синхронизация данных из кэша с диском. Пример:

    ```c
    int lab2_fsync(int fd)
    ```

Операции с диском разработанного блочного кеша должны производиться в обход page cache используемой ОС.

В рамках проверки работоспособности разработанного блочного кэша необходимо адаптировать указанную преподавателем программу-загрузчик из ЛР 1, добавив использование кэша. Запустите программу и убедитесь, что она корректно работает. Сравните производительность до и после.

## Обзор кода

Непосредственно логика библиотеки располагается в директории `src/lib/`.

В `caching.zig` находится реализация кэша.

В `dio.zig` находится реализация библиотечных функций по заданию

В остальных файлах находятся тесты и вспомогательные функции.

Получение страницы в кэше реализовано по алгоритму `Clock`. Функция:

```zig
pub fn getPage(self: *ClockCache, page_id: usize) !?*Frame {
    if (find_frame_id_by_page_id(self, page_id)) |frame_id| {
        const frame_info = &self.frame_infos[frame_id];
        frame_info.pin_count += 1;
        return frame_info.frame;
    }

    var result: ?*Frame = null;

    while (result == null) {
        var current = &self.frame_infos[self.clock_hand];

        if (current.pin_count == 0 and !current.chance) {
            if (current.dirty) {
                _ = try self.write_to_disk(current.page_id, current.frame.?);
            }
            if (current.frame == null) {
                current.frame = try Frame.init(self.allocator);
            }
            const read_result = try self.read_from_disk(page_id, current.frame.?.data);
            current.frame.?.content_size = @intCast(read_result);

            current.page_id = page_id;
            current.dirty = false;
            current.pin_count = 1;
            current.chance = true;

            result = current.frame;
        } else if (current.pin_count == 0 and current.chance) {
            current.chance = false;
        }

        self.clock_hand = (self.clock_hand + 1) % self.size;
    }

    return result;
}
```

Идея в том, что в отличии от LRU, мы даем страницам "второй шанс" перед их исключением, и идем как стрелка часов - по кругу - пока не найдем подходящее место для новой страницы, по пути отбирая вторые шансы у тех фреймов, у которых они есть.

Непосредственно же функции работы с файлами представлены в `dio.zig` в двух вариантах: для их удобного вызова в zig и C-совместимых. Пример реализации `lseek`:

```zig
pub fn lseek(fd: i32, pos: usize) usize {
    return lab2_lseek(fd, pos);
}

pub export fn lab2_lseek(fd: c_int, pos: u64) size_t {
    const cached_file = getCachedFile(fd) orelse return std.math.maxInt(size_t);
    cached_file.cursor = pos;
    return pos;
}
```

## Сравнение

Размер кэша выставим в 32 блока.

```bash
❯ LD_LIBRARY_PATH=zig-out/lib/
```

### Чтение большого файла целиком (100 раз, 1МБ)

Изначальное предположение - победа варианта без кэша с большим отрывом по времени и кол-ву системных вызовов. Дело в размере кэша - 32 фрейма по 512 байт каждый, хочешь - не хочешь, а вытеснение будет происходить, при том очень часто. В случае же простого read ситуация проще - прочитать разом весь файл за один вызов.

```bash
❯ time ./read_whole_without_cache.elf samples/big.txt
./read_whole_without_cache.elf samples/big.txt  0.00s user 0.01s system 96% cpu 0.010 total
❯ strace -c ./read_whole_without_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
 97.75    0.006203          61       101           read
  2.22    0.000141           1       100           lseek
  0.03    0.000002           0         3           close
  0.00    0.000000           0         8           mmap
  0.00    0.000000           0         3           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         1           brk
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0         3           openat
  0.00    0.000000           0         2           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.006346          27       232         2 total
```

```bash
❯ time ./read_whole_with_cache.elf samples/big.txt
./read_whole_with_cache.elf samples/big.txt  0.09s user 0.39s system 17% cpu 2.801 total
❯ strace -c ./read_whole_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
 99.97    0.518735           2    204802           read
  0.03    0.000137           1        99           lseek
  0.00    0.000003           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         3           brk
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.518875           2    204952         9 total
```

Предположение подтвердилось - вариант с кэшом проиграл по времени исполнения и кол-ву системных вызовов. Как и предполагалось, от кэша нет большого смысла, в том случае, если вытеснение происходит слишком часто. Как вариант - можно увеличить размер кэша и ситуация улучшится.

### Чтение одной и той же части (500 байт) большого (1МБ) файла (1млн. раз)

Изначальное предположение - победа/ничья кэша. В этот раз общий объем читаемых данных спокойно укладывается в кэш, а значит, он принесет пользу.

```bash
❯ time ./read_500_without_cache.elf samples/big.txt
./read_500_without_cache.elf samples/big.txt  0.06s user 0.21s system 99% cpu 0.270 total
❯ strace -c ./read_500_without_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
 54.26    1.238800           1   1000001           read
 45.74    1.044390           1   1000000           lseek
  0.00    0.000002           0         3           close
  0.00    0.000000           0         8           mmap
  0.00    0.000000           0         3           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         1           brk
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0         7         4 openat
  0.00    0.000000           0         2           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    2.283192           1   2000036         6 total
```

```bash
❯ time ./read_500_with_cache.elf samples/big.txt
./read_500_with_cache.elf samples/big.txt  0.15s user 0.00s system 94% cpu 0.155 total
❯ strace -c ./read_500_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
  0.00    0.000000           0         3           read
  0.00    0.000000           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         3           brk
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.000000           0        54         9 total
```

Это оказалось правдой - разница в кол-ве системных вызовов огромна, при том разница в производительности не так велика - вероятно, это совокупность:

- работы кэша по умолчанию
- оверхеда логики кастомного кэша

## Выводы

Таким образом, кэш - не всемогущая волшебная палочка, и он подходит далеко не под все сценарии. Однако, в специфичных случаях использование кэширования может привести к росту производительности. Помимо этого, важно так же понимать контекст, в котором он используется - для выбора правильного вида кэша (например, по политике вытеснения) - иначе можно споткнуться о неэффективное использование кэша.

В общем случае Direct IO не приносит большой пользы и может лишь усложнить систему - поэтому его использование нужно оправдывать для конкретных случаев. Тем не менее, в определенных сценариях (например, когда производится частый доступ к определенной части файла), кэш может сыграть важную роль в повышении производительности - поэтому Direct IO и кастомная буферизация используются в СУБД, СХД и схожих областях - где данные довольно однородны, "делимы" на чанки и со стороны разрабатываемой системы можно делать суждения о том, какие операции над какими частями каких файлов производятся в определенных случаях.

## Анализ производительности и оптимизации

Подготовим окружение:

```bash
sudo sysctl kernel.perf_event_paranoid=-1 # позволяем пользователям пользоваться всеми фичами perf
sudo sysctl kernel.kptr_restrict=0 # перестаем скрывать адреса ядра в procfs

export LD_LIBRARY_PATH=zig-out/lib/ # путь до нашей shared-либы
```

Размер кэша установим в 512.

### Базовый вид

### read-500

```bash
❯ time ./read_500_with_cache.elf samples/big.txt
./read_500_with_cache.elf samples/big.txt  1.25s user 0.00s system 99% cpu 1.258 total
```

```bash
❯ strace -c ./read_500_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
  0.00    0.000000           0         3           read
  0.00    0.000000           0         4           close
  0.00    0.000000           0         1           lseek
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         3           brk
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.000000           0        55         9 total
```

```bash
❯ ./scripts/flamegraph.bash ext/FlameGraph result/read-500-basic.svg ./read_500_with_cache.elf samples/big.txt
```

![read-500-basic](result/read-500-basic.svg)

### read-whole

```bash
❯ time ./read_whole_with_cache.elf samples/big.txt
./read_whole_with_cache.elf samples/big.txt  0.59s user 0.44s system 31% cpu 3.248 total
```

```bash
❯ strace -c ./read_whole_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
 74.04    0.508620           2    204802           read
 25.96    0.178353           0    204800           lseek
  0.00    0.000007           1         5           brk
  0.00    0.000002           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.686982           1    409655         9 total
```

```bash
❯ ./scripts/flamegraph.bash ext/FlameGraph result/read-whole-basic.svg ./read_whole_with_cache.elf samples/big.txt
```

![read-whole-basic](result/read-whole-basic.svg)

## Оптимизация lseek

Как видно, даже с наличием кэша, часто дергается системный вызов `lseek`. Введем в кэш свой курсор, будем его поддерживать и, если необходимо сменить позицию в файле, проверять, а не находимся ли мы уже на этой позиции.

Не забудем перекомпилить после изменений:

```bash
❯ zig build
❯ make read-showcase
```

Для отката изменений достаточно закомментировать все использования поля `cursor` в `ClockCache`.

### read-500

```bash
❯ time ./read_500_with_cache.elf samples/big.txt
./read_500_with_cache.elf samples/big.txt  1.17s user 0.00s system 99% cpu 1.181 total
```

```bash
❯ strace -c ./read_500_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
  0.00    0.000000           0         3           read
  0.00    0.000000           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         3           brk
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.000000           0        54         9 total
```

```bash
❯ ./scripts/flamegraph.bash ext/FlameGraph result/read-500-lseek-optimized.svg ./read_500_with_cache.elf samples/big.txt
```

![read-500-lseek-optimized](result/read-500-lseek-optimized.svg)

### read-whole

```bash
❯ time ./read_whole_with_cache.elf samples/big.txt
./read_whole_with_cache.elf samples/big.txt  0.47s user 0.48s system 30% cpu 3.172 total
```

```bash
❯ strace -c ./read_whole_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
 99.97    0.505419           2    204802           read
  0.02    0.000114           1        99           lseek
  0.00    0.000013           2         5           brk
  0.00    0.000003           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.505549           2    204954         9 total
```

```bash
❯ ./scripts/flamegraph.bash ext/FlameGraph result/read-whole-lseek-optimized.svg ./read_whole_with_cache.elf samples/big.txt
```

![read-whole-lseek-optimized](result/read-whole-lseek-optimized.svg)

Пусть и небольшой, но прирост в производительности заметен.

Сокращение кол-ва lseek не привело к сильному сокращению `sys` - сыграло роль, что системное кэширование и оптимизации никто не отменял :)

## Оптимизация ассоциации page_id - frame_id через hashmap

Вместо наивного поиска проходом по массиву frame_infos, заведем мапу и будем поддерживать ассоциацию там, что будет играть тем большую роль в повышении производительности, чем больше будет размер кэша.

### read-500

```bash
❯ time ./read_500_with_cache.elf samples/big.txt
./read_500_with_cache.elf samples/big.txt  1.18s user 0.00s system 99% cpu 1.191 total
```

```bash
❯ strace -c ./read_500_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
  0.00    0.000000           0         3           read
  0.00    0.000000           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         3           brk
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.000000           0        54         9 total
```

```bash
❯ ./scripts/flamegraph.bash ext/FlameGraph result/read-500-hashmap.svg ./read_500_with_cache.elf samples/big.txt
```

![read-500-hashmap](result/read-500-hashmap.svg)

### read-whole

```bash
❯ time ./read_whole_with_cache.elf samples/big.txt
./read_whole_with_cache.elf samples/big.txt  1.55s user 0.42s system 47% cpu 4.191 total
```

```bash
❯ strace -c ./read_whole_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
 99.98    0.245817           1    204802           read
  0.02    0.000052           0        99           lseek
  0.00    0.000008           1         5           brk
  0.00    0.000001           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.245878           1    204954         9 total
```

```bash
❯ ./scripts/flamegraph.bash ext/FlameGraph result/read-whole-hashmap.svg ./read_whole_with_cache.elf samples/big.txt
```

![read-whole-hashmap](result/read-whole-hashmap.svg)

Оптимизация не сработала - кэш довольно маленький, случился оверхед.

## Оптимизация с помощью флага билда

Откатим неудачную попытку с мапой и укажем `--release=fast` при билде.

### read-500

```bash
❯ time ./read_500_with_cache.elf samples/big.txt
./read_500_with_cache.elf samples/big.txt  0.15s user 0.00s system 95% cpu 0.165 total
```

```bash
❯ strace -c ./read_500_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
  0.00    0.000000           0         3           read
  0.00    0.000000           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         3           brk
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.000000           0        54         9 total
```

```bash
❯ ./scripts/flamegraph.bash ext/FlameGraph result/read-500-release-fast.svg ./read_500_with_cache.elf samples/big.txt
```

![read-500-release-fast](result/read-500-release-fast.svg)

### read-whole

```bash
❯ time ./read_whole_with_cache.elf samples/big.txt
./read_whole_with_cache.elf samples/big.txt  0.17s user 0.52s system 23% cpu 2.914 total
```

```bash
❯ strace -c ./read_whole_with_cache.elf samples/big.txt
% time     seconds  usecs/call     calls    errors syscall
------ ----------- ----------- --------- --------- ----------------
 99.97    0.625591           3    204802           read
  0.02    0.000151           1        99           lseek
  0.00    0.000009           1         5           brk
  0.00    0.000002           0         4           close
  0.00    0.000000           0        13           mmap
  0.00    0.000000           0         4           mprotect
  0.00    0.000000           0         1           munmap
  0.00    0.000000           0         2           pread64
  0.00    0.000000           0         1         1 access
  0.00    0.000000           0         1           execve
  0.00    0.000000           0         1           getcwd
  0.00    0.000000           0         2         1 arch_prctl
  0.00    0.000000           0         1           set_tid_address
  0.00    0.000000           0        11         7 openat
  0.00    0.000000           0         3           newfstatat
  0.00    0.000000           0         1           set_robust_list
  0.00    0.000000           0         1           prlimit64
  0.00    0.000000           0         1           getrandom
  0.00    0.000000           0         1           rseq
------ ----------- ----------- --------- --------- ----------------
100.00    0.625753           3    204954         9 total
```

```bash
❯ ./scripts/flamegraph.bash ext/FlameGraph result/read-whole-release-fast.svg ./read_whole_with_cache.elf samples/big.txt
```

![read-whole-release-fast](result/read-whole-release-fast.svg)

## Сравним стандартный билд и release=fast

```bash
❯ ls -lah zig-out/lib/libdio.so
-rwxr-xr-x 1 sultanowskii sultanowskii 2.2M Dec  5 22:07 zig-out/lib/libdio.so
❯ zig build --release=fast
❯ ls -lah zig-out/lib/libdio.so
-rwxr-xr-x 1 sultanowskii sultanowskii 39K Dec  5 22:08 zig-out/lib/libdio.so
```

И заглянем внутрь, посмотрим на функции

| default | fast |
|---------|------|
| ![default](result/functions-default.png) | ![fast](result/functions-release-fast.png) |
| 1148 | 31 |

В `fast`-бинаре всего 31 функции. Многие вещи были явно заинлайнены, оптимизированы и просто "не добавлены" (в сравнении со стандартным вариантом).

Это можно увидеть на примере псевдокода функции `dioc.lab2_open`:

| default | fast |
|---------|------|
| ![default](result/open-pseudocode-default.png) | ![fast](result/open-pseudocode-release-fast.png) |

На первом скриншоте все более-менее понятно и близко к действительности - не заинлайнилось ничего.

Если вчитаться в логику, то на втором скриншоте можно разобрать:

- Очевидный open на 9 строке
- Явно соптимизированный возврат ошибки и `catch { return -1; }` на строке 62
- `caching.ClockCache.init()`:
  - Инициализация полей в рамках конструктора на строках 19-33
  - Установка всех `FrameInfo` в `default()`-ое значение на строках 36-44
- `files.CachedFile.init()`:
  - Инциализация `CachedFile` на строках 46-52
- `setCachedFile()` на строке 53

По аналогии со всеми остальными функциями - компилятор постарался "сжать" и "сократить" итоговый код как можно сильнее, за счет чего в последнем измерении заметен прирост в скорости.
