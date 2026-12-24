/* CLBG benchmark: k-nucleotide (C, single-threaded, self-contained hash table)
 *
 * Uses the standard single-threaded algorithm: reads the FASTA sequence THREE
 * from stdin, counts all 1/2-mers for frequency tables and all 3/4/6/12/18-mers
 * for the requested sequence counts using a general open-addressing hash table
 * implemented in this file (no external headers or libraries).
 */

#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif

#define MAXIMUM_OUTPUT_LENGTH 4096

typedef intptr_t intnative_t;

typedef struct {
    uint64_t key;
    uint32_t value;
} element;

typedef struct {
    uint64_t *keys;
    uint32_t *values;
    uint8_t *occupied;
    size_t capacity;
    size_t size;
} u64_count_map;

static void map_oom(void) {
    fprintf(stderr, "out of memory\n");
    exit(1);
}

static void map_init(u64_count_map *map) {
    map->keys = NULL;
    map->values = NULL;
    map->occupied = NULL;
    map->capacity = 0;
    map->size = 0;
}

static void map_release(u64_count_map *map) {
    free(map->keys);
    free(map->values);
    free(map->occupied);
    map_init(map);
}

static uint64_t mix_u64(uint64_t value) {
    value ^= value >> 30;
    value *= 0xbf58476d1ce4e5b9ULL;
    value ^= value >> 27;
    value *= 0x94d049bb133111ebULL;
    value ^= value >> 31;
    return value;
}

static void map_allocate(u64_count_map *map, size_t capacity) {
    uint64_t *keys = (uint64_t *)malloc(capacity * sizeof(uint64_t));
    uint32_t *values = (uint32_t *)malloc(capacity * sizeof(uint32_t));
    uint8_t *occupied = (uint8_t *)calloc(capacity, sizeof(uint8_t));
    if (!keys || !values || !occupied) map_oom();
    map->keys = keys;
    map->values = values;
    map->occupied = occupied;
    map->capacity = capacity;
    map->size = 0;
}

static void map_grow(u64_count_map *map, size_t new_capacity) {
    size_t old_capacity = map->capacity;
    uint64_t *old_keys = map->keys;
    uint32_t *old_values = map->values;
    uint8_t *old_occupied = map->occupied;
    map_allocate(map, new_capacity);
    size_t mask = new_capacity - 1;
    for (size_t i = 0; i < old_capacity; i++) {
        if (!old_occupied[i]) continue;
        uint64_t key = old_keys[i];
        size_t slot = (size_t)mix_u64(key) & mask;
        while (map->occupied[slot]) slot = (slot + 1) & mask;
        map->occupied[slot] = 1;
        map->keys[slot] = key;
        map->values[slot] = old_values[i];
        map->size++;
    }
    free(old_keys);
    free(old_values);
    free(old_occupied);
}

static void map_reserve(u64_count_map *map, size_t expected) {
    if (expected == 0 || map->capacity != 0) return;
    size_t needed = expected + expected / 2 + 16;
    size_t capacity = 16;
    while (capacity < needed && capacity <= (SIZE_MAX >> 1)) {
        capacity <<= 1;
    }
    if (capacity < needed) map_oom();
    map_grow(map, capacity);
}

static void map_increment(u64_count_map *map, uint64_t key) {
    if (map->capacity == 0) map_grow(map, 16);
    if ((map->size + 1) * 10 >= map->capacity * 7) {
        map_grow(map, map->capacity << 1);
    }
    size_t mask = map->capacity - 1;
    size_t slot = (size_t)mix_u64(key) & mask;
    while (map->occupied[slot]) {
        if (map->keys[slot] == key) {
            map->values[slot]++;
            return;
        }
        slot = (slot + 1) & mask;
    }
    map->occupied[slot] = 1;
    map->keys[slot] = key;
    map->values[slot] = 1;
    map->size++;
}

static int map_get(const u64_count_map *map, uint64_t key, uint32_t *value) {
    if (map->capacity == 0) return 0;
    size_t mask = map->capacity - 1;
    size_t slot = (size_t)mix_u64(key) & mask;
    while (map->occupied[slot]) {
        if (map->keys[slot] == key) {
            *value = map->values[slot];
            return 1;
        }
        slot = (slot + 1) & mask;
    }
    return 0;
}

static const unsigned char nucleotide_code[256] = {
    ['A'] = 0, ['C'] = 1, ['G'] = 2, ['T'] = 3,
    ['a'] = 0, ['c'] = 1, ['g'] = 2, ['t'] = 3,
};

static const char nucleotide_chars[4] = { 'A', 'C', 'G', 'T' };

static int element_compare(const void *left_ptr, const void *right_ptr) {
    const element *left = (const element *)left_ptr;
    const element *right = (const element *)right_ptr;
    if (left->value < right->value) return 1;
    if (left->value > right->value) return -1;
    return left->key > right->key ? 1 : -1;
}

static size_t count_reserve_hint(intnative_t length, intnative_t k) {
    if (k <= 0 || k >= 32) return 0;
    uint64_t space = (uint64_t)1 << (2 * k);
    uint64_t positions = length > k ? (uint64_t)(length - k + 1) : 0;
    uint64_t expected = positions < space ? positions : space;
    if (expected > (uint64_t)SIZE_MAX) return (size_t)SIZE_MAX / 2;
    return (size_t)expected;
}

static void count_kmers(u64_count_map *map,
                        const unsigned char *polynucleotide,
                        intnative_t polynucleotide_length,
                        intnative_t k) {
    map_init(map);
    map_reserve(map, count_reserve_hint(polynucleotide_length, k));
    uint64_t key = 0;
    const uint64_t mask = ((uint64_t)1 << (2 * k)) - 1;

    for (intnative_t i = 0; i < k - 1; i++)
        key = (key << 2 & mask) | polynucleotide[i];

    for (intnative_t i = k - 1; i < polynucleotide_length; i++) {
        key = (key << 2 & mask) | polynucleotide[i];
        map_increment(map, key);
    }
}

static void generate_frequencies(const unsigned char *polynucleotide,
                                 intnative_t polynucleotide_length,
                                 intnative_t desired_length,
                                 char *output) {
    u64_count_map hash_table;
    count_kmers(&hash_table, polynucleotide, polynucleotide_length, desired_length);

    intnative_t count = (intnative_t)hash_table.size;
    element *elements = (element *)malloc((count > 0 ? (size_t)count : 1) * sizeof(element));
    if (!elements) map_oom();
    intnative_t pos = 0;
    for (size_t i = 0; i < hash_table.capacity; i++) {
        if (hash_table.occupied[i]) {
            elements[pos++] = (element){ hash_table.keys[i], hash_table.values[i] };
        }
    }
    map_release(&hash_table);
    qsort(elements, (size_t)count, sizeof(element), element_compare);

    int out_pos = 0;
    for (intnative_t i = 0; i < count; i++) {
        char oligo[32];
        uint64_t k = elements[i].key;
        for (intnative_t j = desired_length - 1; j >= 0; j--) {
            oligo[j] = nucleotide_chars[k & 3];
            k >>= 2;
        }
        oligo[desired_length] = '\0';
        out_pos += snprintf(output + out_pos, MAXIMUM_OUTPUT_LENGTH - (size_t)out_pos,
                            "%s %.3f\n", oligo,
                            100.0 * (double)elements[i].value
                            / (double)(polynucleotide_length - desired_length + 1));
    }
    free(elements);
}

static void generate_count(const unsigned char *polynucleotide,
                           intnative_t polynucleotide_length,
                           const char *oligonucleotide,
                           char *output) {
    intnative_t oligo_length = (intnative_t)strlen(oligonucleotide);
    u64_count_map hash_table;
    count_kmers(&hash_table, polynucleotide, polynucleotide_length, oligo_length);

    uint64_t key = 0;
    for (intnative_t i = 0; i < oligo_length; i++)
        key = (key << 2) | nucleotide_code[(unsigned char)oligonucleotide[i]];

    uint32_t found = 0;
    uint64_t count = map_get(&hash_table, key, &found) ? (uint64_t)found : 0;
    snprintf(output, MAXIMUM_OUTPUT_LENGTH, "%llu\t%s", (unsigned long long)count, oligonucleotide);
    map_release(&hash_table);
}

int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdin), _O_BINARY);
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    static char input_buf[1u << 20];
    setvbuf(stdin, input_buf, _IOFBF, sizeof input_buf);

    char buffer[4096];
    while (fgets(buffer, sizeof buffer, stdin) &&
           memcmp(">THREE", buffer, sizeof(">THREE") - 1)) {
    }

    intnative_t capacity = 1048576;
    intnative_t length = 0;
    unsigned char *poly = (unsigned char *)malloc((size_t)capacity);
    if (!poly) map_oom();
    while (fgets(buffer, sizeof buffer, stdin) && buffer[0] != '>') {
        for (intnative_t i = 0; buffer[i] != '\0'; i++) {
            if (buffer[i] != '\n' && buffer[i] != '\r') {
                if (length == capacity) {
                    capacity *= 2;
                    unsigned char *p = (unsigned char *)realloc(poly, (size_t)capacity);
                    if (!p) map_oom();
                    poly = p;
                }
                poly[length++] = nucleotide_code[(unsigned char)buffer[i]];
            }
        }
    }

    char output[MAXIMUM_OUTPUT_LENGTH];
    generate_frequencies(poly, length, 1, output);
    printf("%s\n", output);
    generate_frequencies(poly, length, 2, output);
    printf("%s\n", output);
    const char *targets[5] = {
        "GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT",
    };
    for (int i = 0; i < 5; i++) {
        generate_count(poly, length, targets[i], output);
        printf("%s\n", output);
    }
    free(poly);
    return 0;
}
