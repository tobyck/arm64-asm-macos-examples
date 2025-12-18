.set BUF_LEN, 21

.data
buf: .space BUF_LEN

.section __TEXT,__const
prompt: .asciz "Enter a number: "
response: .asciz "Double your number is: "
newline: .asciz "\n"

.text
.global _start

_start:
	// print first prompt
	adrp x0, prompt@PAGE
	add x0, x0,	prompt@PAGEOFF
	bl print

	// read input to buf
	mov x16, 3				// syscall = read
	mov x0, 0 				// fd = stdin
	adrp x1, buf@PAGE		// write to `buf`
	add	x1,	x1,	buf@PAGEOFF
	mov x2, BUF_LEN			// max bytes to read
	svc 0

	mov x1, x0				// x1 = bytes read
	adrp x0, buf@PAGE		// x0 = buf to convert to in
	add	x0,	x0,	buf@PAGEOFF
	bl atoi					// convert input to an int in x0

	// double it
	mov x1, 2
	mul x0, x0, x1

	// convert int back to string in `buf`
	mov x2, x0 				// x2 = int to convert to string
	adrp x0, buf@PAGE 		// x0 = buf to write to
	add	x0,	x0,	buf@PAGEOFF
	mov x1, BUF_LEN 		// x1 = size of buf
	bl itoa					// convert int to string and store address in x0

	mov x3, x0				// preserve the string while we print a message

	// print response message
	adrp x0, response@PAGE
	add x0, x0,	response@PAGEOFF
	bl print

	mov x0, x3				// restore the string
	bl print				// print it

	// print new line
	adrp x0, newline@PAGE
	add x0, x0,	newline@PAGEOFF
	bl print

	mov x16, 1	// syscall = exit
	mov x0, 0	// status code = 0
	svc 0

// args:
// 	x0 = address to write from
print:
	mov x1, x0
print_scan_loop:
	ldrb w2, [x1]
	cbz w2, print_syscall
	add x1, x1, 1
	b print_scan_loop
print_syscall:
	sub x2, x1, x0 	// num of bytes to write = end of buffer - start
	mov x1, x0 		// address of buffer = x0
	mov x0, 1 		// fd = stdout
	mov x16, 4 		// syscall = write
	svc 0
	ret

// args:
//	x0 = address of buffer
// returns:
//	x0 = the int
// internal:
//	x0 = current address to read from
//	x1 = the int as it's built
//	x2 = is the number negative? (0 or 1)
//	x3 = the char/digit read
//	x4 = 10
atoi:
	// intialise registers (see comments above)
	mov x1, 0
	mov w2, 0

	ldrb w3, [x0] // read first char into x3

	// if we encounter a '+' allow it, advance x0 and continue normally
	cmp x3, '+'
	beq atoi_advance_one

	// if the first char is not '+' or '-' continue straight into the loop,
	// if it's a non-digit, it will be detected there and 0 will be returned
	cmp x3, '-'
	bne atoi_parse_loop

	// if the first char is '-'
	mov w2, 1 // flag that it's negative
atoi_advance_one:
	add x0, x0, 1 // advance x0
atoi_parse_loop:
	ldrb w3, [x0], 1 // read next char into x3 and inc x0
	cbz w3, atoi_end

	// if char is not '0'-'9' then end
	cmp x3, '0'
	blt atoi_end
	cmp x3, '9'
	bgt atoi_end

	sub x3, x3, '0' // convert ascii code to int
	mov x4, 10
	mul x1, x1, x4	// int *= 10
	add x1, x1, x3	// int += digit

	b atoi_parse_loop
atoi_end:
	mov x0, x1
	cbz w2, atoi_return
	neg x0, x0
atoi_return:
	ret

// args:
// 	x0 = address of buffer
//	x1 = size of buffer
// 	x2 = int
// returns:
// 	x0 = address of buffer
// internal:
//	x3 = address to write next char to
//	x4 = flag for if number is negative (1 if neg)
//  x5 = see comments, used for a few things
// 	x6 = 10
itoa:
	// x3 = x0 + x1 (address of byte immediately after buffer)
	mov x3, x0		// x3 = x0
	add x3, x3, x1	// x3 += x1

	// store null byte at the end but move x3 down by 1 first
	strb wzr, [x3, -1]!

	// by default flag that number is non-negative
	mov x4, 0

	// skip to normal logic for non-negative numbers
	cmp	x2,	0
	bge itoa_loop

	// we end up here for negative numbers
	mov x4, 1 	// flag that the number is negative
	neg x2, x2  // negate it before we proceed with the normal logic
itoa_loop:
	mov x5, x2 			// remember what x2 was in x5
	mov x6, 10
	udiv x2, x2, x6 	// x2 /= 10
	msub x5, x2, x6, x5 // remainder (in x5) = old x2 - quotient * 10
	add x5, x5, '0' 	// turn digit into its ascii code
	strb w5, [x3, -1]!	// decrement address and store char in buffer
	cbnz x2, itoa_loop	// continue until quotient = 0

	// skip to normal end stage if number wasn't negative
	cmp x4, 1
	bne itoa_end

	// otherwise store a '-' before the number in the buffer
	mov w5, '-'
	strb w5, [x3, -1]!
itoa_end:
	mov x0, x3 // store address of first char in x0
	ret
