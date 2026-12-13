#include <stdio.h>
#include <time.h>

char *pixels = "0123456789ABCDEF";

int main() {
    struct timespec start;
    timespec_get(&start, TIME_UTC);
    for (int py = 0; py < 22; py++) {
        for (int px = 0; px < 32; px++) {
            double xz = (double)px*3.5/32.0-2.5;
            double yz = (double)py*2.0/22.0-1.0;
            double x = 0;
            double y = 0;
            int i;
            for (i = 0; i < 15; i++) {
                if (x*x+y*y > 4.0) {
                    break;
                }
                double xt = x*x - y*y + xz;
                y = 2.0*x*y + yz;
                x = xt;
            }
            printf("%c", pixels[i-1]);
        }
        printf("\n");
    }
    struct timespec end;
    timespec_get(&end, TIME_UTC);
    long delta = end.tv_sec - start.tv_sec;
    delta = delta * 1000000000 + end.tv_nsec - start.tv_nsec;
    printf("Time = %lf seconds\n", (double)delta / 1000000000.0);

}

