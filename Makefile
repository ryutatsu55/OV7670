CFLAGS_MODULE=-fno-pic
obj-m := motion_test.o
all:
	make -C ../linux-socfpga ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- M=$(PWD) modules
clean:
	make -C ../linux-socfpga ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- M=$(PWD) clean
