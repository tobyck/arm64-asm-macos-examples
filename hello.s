.section __TEXT,__const
msg: .asciz "Hello, World!\n"
msg_len = . - msg

.text
.global _start
.align 4

_start:
	// print message
	mov		x16, 4				// syscall = write
	mov		x0,  1				// output = stdout
	adrp 	x1,  msg@PAGE		// to write = msg
	add 	x1,  x1, msg@PAGEOFF
	mov 	x2,  msg_len		// length = msg_len
	svc 0
	
	// exit
	mov 	x16, 1	// syscall = exit
	mov 	x0,  0	// status code = 0
	svc 0
