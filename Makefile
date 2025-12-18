BUILD_DIR := build

.PHONY: clean run %
.PRECIOUS: $(BUILD_DIR)/%
.SUFFIXES: # this makes the %: rule work for some reason

$(BUILD_DIR)/%.o: %.s
	@echo "Assembling $<"
	@mkdir -p $(BUILD_DIR)
	@as -g $< -o $@

$(BUILD_DIR)/%: $(BUILD_DIR)/%.o
	@echo "Linking $<"
	@ld \
		$< \
		-o $@ \
		-e _start \
		-lSystem \
		-syslibroot $(shell xcrun --show-sdk-path)
	@echo "Built binary '$@' successfully"

%: $(BUILD_DIR)/%
	@: # this no-op needs to be here for some reason

run-%: $(BUILD_DIR)/%
	@./$<

clean:
	rm -rf $(BUILD_DIR)
