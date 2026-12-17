/* MSVC port-I/O intrinsics that clang-cl emits as calls in kernel mode cross-builds.
 * hwmon.c / uma_transport.c (SuperIO / BC-250 paths) are disabled under BC250_PS5. */
void __outbyte(unsigned short Port, unsigned char Data) { __asm__ __volatile__("outb %0, %1" : : "a"(Data), "Nd"(Port)); }
unsigned char __inbyte(unsigned short Port) { unsigned char v; __asm__ __volatile__("inb %1, %0" : "=a"(v) : "Nd"(Port)); return v; }
