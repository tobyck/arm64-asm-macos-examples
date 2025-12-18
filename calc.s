.section __TEXT,__const
welcome_msg: .asciz "Welcome! Use Ctrl+C to exit.\n"
prompt: .asciz "> "
newline: .asciz "\n"
bracket_mismatch_msg: .asciz "Mismatching brackets!\n"
unexpected_char_msg: .asciz "Unexpected character(s)!\n"
not_enough_operands_msg: .asciz "Not enough operands!\n"
no_neg_exp_msg: .asciz "No negative exponents allowed. :(\n"

.set MAX_INT_LEN, 21
.set MAX_INPUT, 128
.set TOK_SIZE, 16
.set MAX_SY_STACK_SIZE, MAX_INPUT * TOK_SIZE
.set ASSOC_MASK, 1 << 7

.data
int_as_string: .space MAX_INT_LEN
input_str: .space MAX_INPUT
prec_table: .space 128
op_stack: .space MAX_SY_STACK_SIZE
output_stack: .space MAX_SY_STACK_SIZE

// token layout
// - type (2 bits):
//	0 = int
// 	1 = op
//	2 = open bracket
// - padding (6 bits and 3 bytes so that the type takes 4 bytes)
// - precedence (3 bits to allow for expansion)
// - padding (5 bits and 3 bytes)
// - int (8 bytes) or operator

.text
.global _start

_start:
	// print welcome message
	adrp x0, welcome_msg@PAGE
	add x0, x0, welcome_msg@PAGEOFF
	bl print_str

	// initialise lookup table for operator precendences
	adrp x19, prec_table@PAGE
	add x19, x19, prec_table@PAGEOFF

	// precedences in the table start at 1 so that 0 can indicate null, they
	// are decremented later

	// precedence 1 for + and -
	mov w1, 1
	strb w1, [x19, '+']
	strb w1, [x19, '-']

	// precedence 2 for * and /
	mov w1, 2
	strb w1, [x19, '*']
	strb w1, [x19, '/']

	// precedence 3 for ^
	mov w1, 3
	orr w1, w1, ASSOC_MASK	// store 1 msb of byte to flag right associativity
	strb w1, [x19, '^']

	// precedence 4 for unary minus (which is stored internally as '~' to differentiate)
	mov w1, 4
	orr w1, w1, ASSOC_MASK
	strb w1, [x19, '~']

	// these three address will be loaded into x3, 4 and 5 at the start of every repl iteration
	adrp x23, input_str@PAGE
	add x23, x23, input_str@PAGEOFF
	adrp x24, op_stack@PAGE
	add x24, x24, op_stack@PAGEOFF
	adrp x25, output_stack@PAGE
	add x25, x25, output_stack@PAGEOFF
repl:
	// print prompt
	adrp x0, prompt@PAGE
	add x0, x0, prompt@PAGEOFF
	bl print_str

	// read input
	mov x16, 3 						// syscall = read
	mov x0, 0 						// fd = stdin
	mov x1, x23				 		// buf to read to (input_str)
	mov x2, MAX_INPUT 				// max bytes to read
	svc 0

	cbnz x0, input_success			// continue normally if no eof

	adrp x0, newline@PAGE
	add x0, x0, newline@PAGEOFF
	bl print_str 					// otherwise print newline 
	b repl							// and try again
input_success:
	mov x3, x23 					// x3 = current address to read char from
	mov x4, x24 					// x4 = next addr to write to in op stack
	mov x5, x25 					// x5 = next addr to write to in output stack

	mov w20, 1 // w20 = are we expecting the next token to be a value?
	mov w21, 0 // bracket counter
parse_loop:
	ldrb w6, [x3], 1			// w6 = current char
	
	// pop remaining operators and eval when newline is reached
	cmp w6, '\n'
	beq pop_remaining_ops

	// skip whitespace
	cmp w6, ' '
	beq parse_loop

	mov x9, 0 					// first half of the token (type and precedence)
	mov x10, 0 					// second half (value)

	// go to appropriate labels for brackets (or skip)
	cmp w6, '('
	beq push_open_bracket
	cmp w6, ')'
	beq pop_until_close_loop
	b not_bracket

push_open_bracket:
	mov w9, 2 					// type for open bracket = 2
	mov w20, 1 					// flag that we are now expecting a value
	add w21, w21, 1				// increment bracket counter
	b push_op
pop_until_close_loop:
	subs x7, x4, x24			// difference between start and end of stack
	ble bracket_mismatch		// error if we've emptied the stack and not found the bracket
	ldp x11, x12, [x4, -16]! 	// load token from op stack into x11 and x12
	cmp w11, 2 					// compare with type for open bracket
	beq found_close_bracket
	stp x11, x12, [x5], 16 		// otherwise, push operator to output stack
	b pop_until_close_loop 		// and repeat
found_close_bracket:
	mov w20, 0					// flag that we don't expect a value next
	sub w21, w21, 1				// decrement bracket counter
	b parse_loop
bracket_mismatch:
	// print error message re-prompt
	adrp x0, bracket_mismatch_msg@PAGE
	add x0, x0, bracket_mismatch_msg@PAGEOFF
	bl print_str
	b repl
not_bracket:

	// before we determine if the token is an op or int, handle the special case
	// of '-' which could be unary
	mov w7, 0					// flag that number is not negative by default

	cmp w6, '-'
	bne handle_op_or_int		// skip this part if not '-'

	cmp w20, 1
	bne handle_op_or_int		// if not unary minus then parse as binary op

	mov w7, 1
	mov w9, 1
	mov w10, '~'
	b push_op
handle_op_or_int:
	ldrb w11, [x19, x6] 		// load op data from table
	bic w12, w11, ASSOC_MASK	// w12 = precedence (lowest 7 bits)
	cmp w12, 0					// if precedence is 0 then it's not an op
	beq parse_int				// so it must be an int

	// from here we know it's an operator

	mov w9, 1					// load type (1) into lower half
	mov w20, 1					// flag that after this we expect a value

	sub w12, w12, 1 			// see earlier comment re. lookup table.
	lsl x13, x12, 32			// shift left 32 bits so that
	orr x9, x9, x13				// precedence is inserted into upper half.
	mov w10, w6					// load char into second half of token
	
	// the token is now ready in x9 and x10

pop_op_loop:
	subs x13, x4, x24			// difference between start and end of stack
	beq push_op					// don't pop if no ops on stack
	ldp x13, x14, [x4, -16]		// peek at operator at top of operator stack
	cmp w13, 2					// don't pop anything if type = 2 (open bracket)
	beq push_op		
	lsr x15, x13, 32			// x14 = precedence of operator at top
	cmp w15, w12				// compare precedence of top op with current one
	bgt pop_op_to_output		// if it's higher then pop the top op first
	beq check_left_assoc		// if it's equal, check for left assoc. may also pop.
	b push_op					// otherwise push immediately
check_left_assoc:
	tbnz w11, 7, push_op
pop_op_to_output:
	sub x4, x4, 16				// "remove" token from stack
	stp x13, x14, [x5], 16		// push new token to output stack
	b pop_op_loop
push_op:
	stp x9, x10, [x4], 16		// push token to op stack
	b parse_loop				// parse next token

parse_int:
	// error if next char is not a digit
	cmp w6, '0'
	blt unexpected_char
	cmp w6, '9'
	bgt unexpected_char

	sub x3, x3, 1				// since x3 was incremented at the top of parse_loop,
								// x3 will now point at the second digit (if number)
								// so we need to decrement it
parse_int_loop:
	ldrb w6, [x3]				// load next char into w6

	cmp w6, '0' 				// push int to output if non-digit found
	blt push_int
	cmp w6, '9'
	bgt push_int

	add x3, x3, 1				// increment address to next read from

	sub w6, w6, '0'				// convert char to digit
	mov x11, 10
	mul x10, x10, x11			// multiply current value by 10
	add x10, x10, x6			// add the new digit
	b parse_int_loop
push_int:
	cbz w7, push_int_non_neg	// skip negation if number is positive
	neg x10, x10				// negate if w7 != 0
push_int_non_neg:
	stp x9, x10, [x5], 16		// push token to output stack
	mov w20, 0					// flag that we don't expect the next token to be a value
	b parse_loop

unexpected_char:
	// print error message 
	adrp x0, unexpected_char_msg@PAGE
	add x0, x0, unexpected_char_msg@PAGEOFF
	bl print_str
	b repl

pop_remaining_ops:
	subs x6, x4, x24			// x6 = difference between start and end of op stack
	ble eval					// end loop and eval if we've popped all ops

	ldp x9, x10, [x4, -16]!		// pop token from op stack
	stp x9, x10, [x5], 16		// push to output stack
	b pop_remaining_ops			// loop

eval:
	subs x3, x5, x25			// difference between start and end of output stack
	beq repl					// if 0 (i.e. no tokens) then re-prompt

	cbnz w21, bracket_mismatch	// w21 != 0 if brackets are uneven

	mov x4, x24 				// op stack will be repurposed for evaluation
								// (x4 = next addr to write)
	mov x3, x5 					// x3 = address past the last token in the output stack
								// (so stop evalutating when x5 = x3)
	mov x5, x25 				// x5 = addr of next token
eval_loop:
	cmp x5, x3					// if we've read all tokens then print result
	beq print_result

	ldp x6, x7, [x5], 16		// load token into x6 and x7

	cbz w6, eval_push_int		// if type = 0
	cmp w6, 1					// if type = 1
	beq eval_operator

eval_push_int:
	str x7, [x4], 8				// push int to eval stack
	b eval_loop

eval_operator:
	sub x9, x4, x24				// x9 = size of eval stack
	cmp w7, '~'					// check for unary minus
	mov x11, 8					// constants for csel
	mov x12, 16
	csel x10, x11, x12, eq		// x10 = min bytes required in eval stack
	cmp x9, x10					// compare size of eval stack with minimum required
	blt not_enough_operands
	b enough_operands
not_enough_operands:
	// print error and re-prompt
	adrp x0, not_enough_operands_msg@PAGE
	add x0, x0, not_enough_operands_msg@PAGEOFF
	bl print_str
	b repl
enough_operands:
	cmp x10, 8					// check if only one operand (8 bytes) is needed
	beq pop_one_operand
	b pop_two_operands
pop_one_operand:
	ldr x9, [x4, -8]!
	b select_op
pop_two_operands:
	ldp x9, x10, [x4, -16]!

select_op:
	cmp w7, '+'
	beq eval_add
	cmp w7, '-'
	beq eval_sub
	cmp w7, '*'
	beq eval_mul
	cmp w7, '/'
	beq eval_div
	cmp w7, '^'
	beq eval_pow
	cmp w7, '~'
	beq eval_neg

// all of these eval_<op> branches will store the result in x9

eval_add:
	add x9, x9, x10
	b eval_push_result
eval_sub:
	sub x9, x9, x10
	b eval_push_result
eval_mul:
	mul x9, x9, x10
	b eval_push_result
eval_div:
	sdiv x9, x9, x10
	b eval_push_result
eval_pow:
	mov x11, x9 				// x11 = base (multiply by this each time)
	mov x9, 1					// result will be built here
	cmp x10, 0					// if exponent = 0,
	beq eval_push_result		// then return early with 1.
	blt eval_pow_neg_exp		// error if exp < 0
eval_pow_loop:
	mul x9, x9, x11				// multiply result by base
	subs x10, x10, 1			// x10 will count how many iterations remaining
	bgt eval_pow_loop 			// repeat until no iterations left
	b eval_push_result
eval_pow_neg_exp:
	// print error message and re-prompt if negative exponent found
	adrp x0, no_neg_exp_msg@PAGE
	add x0, x0, no_neg_exp_msg@PAGEOFF
	bl print_str
	b repl
eval_neg:
	neg x9, x9

eval_push_result:
	str x9, [x4], 8				// push result of operation to eval stack
	b eval_loop

print_result:
	ldr x0, [x4, -8]			// load top of eval stack into x0 for print_int
	bl print_int

	adrp x0, newline@PAGE
	add x0, x0, newline@PAGEOFF
	bl print_str

	b repl

// args:
// 	x0 = address to write from 
// internal:
//	x1 = current address to read from when scanning
// 	w2 = current byte when scanning
print_str:
	mov x1, x0
print_str_scan_loop:
	ldrb w2, [x1]				// read next byte
	cbz w2, print_str_syscall 	// make syscall when null byte is found
	add x1, x1, 1				// advance address to next read from
	b print_str_scan_loop		// repeat
print_str_syscall:
	sub x2, x1, x0 				// num of bytes to write = end of buffer - start
	mov x1, x0 					// address of buffer = x0
	mov x0, 1 					// fd = stdout
	mov x16, 4 					// syscall = write
	svc 0
	ret

// args:
// 	x0 = int to print
// internal:
//	x1 = negative number?
//	x2 = address of most recently written char
//	x3 = old x0 value, remainder, and char
print_int:
	stp x29, x30, [sp, -16]!	// push old fp and lr
	mov x29, sp					// fp = sp

	mov x1, 0 // assume positive number

	// start at the byte after the buffer
	adrp x2, int_as_string@PAGE
	add x2, x2, int_as_string@PAGEOFF
	add x2, x2, MAX_INT_LEN

	// store null byte at end
	strb wzr, [x2, -1]!

	// continue to normal loop if number is positive
	cmp x0, 0
	bge print_int_loop

	mov x1, 1				// otherwise flag that it's negative
	neg x0, x0 				// and negate it before proceeding with normal logic
print_int_loop:
	mov x3, x0 				// remember what x0 was
	mov x4, 10
	udiv x0, x0, x4 		// x0 /= 10
	msub x3, x0, x4, x3		// remainder (in x3) = old x0 - quotient * 10
	add x3, x3, '0' 		// turn digit into its ascii code
	strb w3, [x2, -1]!		// decrement address and store char in buffer
	cbnz x0, print_int_loop	// continue until quotient = 0

	// skip to normal end stage if number wasn't negative
	cbz x1, print_int_end

	// otherwise store a '-' before the number in the buffer
	mov w3, '-'
	strb w3, [x2, -1]!
print_int_end:
	mov x0, x2 				// store address of first char in x0
	bl print_str

	mov sp, x29				// restore sp
	ldp x29, x30, [sp], 16	// pop fp and lr
	ret
