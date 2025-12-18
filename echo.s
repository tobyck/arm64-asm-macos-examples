.set BUF_LEN, 256

.data
buf: .space BUF_LEN

.section __TEXT,__const
msg1: .asciz "Enter something: "
msg1_len = . - msg1
msg2: .asciz "You entered: "
msg2_len = . - msg2

.text
.global _start
.align 4

_start:
	adrp 	x0,		msg1@PAGE 	// x0 = msg1
	add 	x0, 	x0, 	msg1@PAGEOFF
	mov 	x1, 	msg1_len 	// x1 = length of msg1
	bl		print				// print msg1

	mov 	x16,	3 			// syscall = read
	mov 	x0, 	0			// read from stdin
	adrp 	x1, 	buf@PAGE 	// write to `buf`
	add		x1,		x1,		buf@PAGEOFF
	mov 	x2, 	BUF_LEN
	svc		0

	mov 	x9,		x0	// temporarily store bytes read

	adrp 	x0,		msg2@PAGE 	// x0 = msg1
	add 	x0, 	x0, 	msg2@PAGEOFF
	mov 	x1, 	msg2_len 	// x1 = length of msg1
	bl		print				// print msg1

	adrp 	x0, 	buf@PAGE 	// load buf into x0 to print
	add		x0,		x0,		buf@PAGEOFF
	mov		x1,		x9 			// x1 = bytes read to buf
	bl 		print

	b 		exit

// takes string in x0 and length in x1
print:
	mov 	x16,	4	// syscall = write
	mov 	x2,		x1 	// length = x1
	mov 	x1,		x0 	// to write = x0
	mov 	x0,		1 	// output = stdout
	svc 	0

	ret

exit:
	mov 	x16, 1	// syscall = exit
	mov 	x0,  0	// status code = 0
	svc 	0
