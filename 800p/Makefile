PYTHON ?= $(or $(firstword $(abspath $(wildcard .venv/bin/python ../.venv/bin/python))),python3)
VIVADO ?= vivado
BUILD := build

.PHONY: verify-game-copy verify-device-compiler sim gui compare-cpu verify-display verify-vm disk audit documents synth verify-cache verify-memory
sim:
	$(MAKE) -C sim sim_server_synth

gui: sim
	$(PYTHON) gui_jmr_js.py

compare-cpu: sim
	$(PYTHON) tests/compare_cpu.py

.PHONY: verify-product
verify-product:
	mkdir -p $(BUILD)
	verilator --cc --exe --build -j 4 --Mdir $(BUILD)/product_tb --top-module jmr_number_product rtl/engines/jmr_number_product.sv $(CURDIR)/tests/tb_number_product.cpp
	$(BUILD)/product_tb/Vjmr_number_product

verify-vm: sim verify-product
	$(PYTHON) tests/check_vm.py

verify-display:
	mkdir -p $(BUILD)
	verilator --binary --timing -j 4 --Mdir $(BUILD)/display_tb --top tb_display rtl/engines/jmr_mini_fb.sv rtl/engines/jmr_fb_present.sv rtl/engines/a200t_display_store.sv tests/tb_display.sv
	$(BUILD)/display_tb/Vtb_display
	verilator --binary --timing -j 4 --Mdir $(BUILD)/scan_tb --top tb_scanout -Wno-fatal rtl/engines/jmr_classic_ui_pkg.sv rtl/engines/jmr_fb_scanout.sv rtl/engines/a200t_display_store.sv tests/tb_scanout.sv
	$(BUILD)/scan_tb/Vtb_scanout
	verilator --binary --timing -j 4 --Mdir $(BUILD)/qualification_scan_tb --top tb_scanout -GHALF_PERIOD_PS=8000 -GSTALL=157 -Wno-fatal rtl/engines/jmr_classic_ui_pkg.sv rtl/engines/jmr_fb_scanout.sv rtl/engines/a200t_display_store.sv tests/tb_scanout.sv
	$(BUILD)/qualification_scan_tb/Vtb_scanout
	verilator --binary --timing -j 4 --Mdir $(BUILD)/video_tb --top tb_video -Wno-fatal rtl/engines/jmr_ui_snapshot.sv rtl/video/jmr_mouse_overlay.sv rtl/video/jmr_text_hdmi_scanout.sv tests/tb_video.sv
	cd vectors && ../$(BUILD)/video_tb/Vtb_video

disk:
	mkdir -p $(BUILD)
	$(PYTHON) tools/sync_toolbox_clients.py
	$(PYTHON) -m tools.toolbox_linker
	$(PYTHON) tools/selfhost.py --write
	$(PYTHON) tools/make_sd_image.py create $(BUILD)/development.img

audit:
	$(PYTHON) tools/audit_toolbox_release.py --source-root . --disk $(BUILD)/development.img --output $(BUILD)/disk-audit.json

documents: sim
	$(PYTHON) sim/macwrite_check.py

synth:
	mkdir -p $(BUILD)
	cd $(BUILD) && $(VIVADO) -mode batch -source ../board/build.tcl


verify-memory:
	@test -f "$(MEMORY_MODEL)" || (echo "Set MEMORY_MODEL to the S80KS5122 Verilog model"; exit 1)
	mkdir -p $(BUILD)
	bash board/test_memory.sh "$(abspath $(MEMORY_MODEL))"

verify-game-copy: sim
	$(PYTHON) tests/check_game_copy.py

verify-device-compiler: sim
	$(PYTHON) tests/check_device_compiler.py

.PHONY: verify-modern
verify-modern: sim
	$(PYTHON) tests/check_modern.py

.PHONY: verify-games verify-game-launches
verify-game-launches:
	$(PYTHON) tests/check_loader_names.py
	$(PYTHON) tests/check_game_scores.py
	node tests/check_pellet_work.cjs
	node tests/check_ladders.cjs
	node tests/check_arcade_play.cjs
	node tests/check_minecraft.cjs
	node tests/check_starwars.cjs
	$(PYTHON) tests/check_game_launches.py

verify-games: sim verify-game-launches
	$(PYTHON) tests/check_donkey_ladder.py
	$(PYTHON) tests/check_game_menu.py
	$(PYTHON) tests/check_native_desktop.py
	$(PYTHON) tests/check_disk_games.py

.PHONY: verify-live-replace
verify-live-replace: sim
	$(PYTHON) tests/check_live_replace.py

.PHONY: verify-serial-sd
verify-serial-sd:
	$(PYTHON) tests/check_serial_card.py
	verilator --binary --timing -Wno-fatal --top tb_serial_sd --Mdir $(BUILD)/serial_sd_tb tests/tb_serial_sd.sv board/jmr_serial_sd.sv rtl/engines/jmr_uart_link.sv
	$(BUILD)/serial_sd_tb/Vtb_serial_sd

.PHONY: verify-media verify-game-javascript
verify-media: sim
	$(PYTHON) tests/check_game_audio.py
	$(PYTHON) tests/check_media_release.py
	verilator --binary --timing -Wno-fatal --top tb_media --Mdir $(BUILD)/media_tb tests/tb_media.sv rtl/engines/jmr_pcm_clips.sv rtl/engines/jmr_media_span.sv rtl/phys/jmr_psg.sv
	$(BUILD)/media_tb/Vtb_media

verify-game-javascript: sim verify-game-keys
	$(PYTHON) tests/check_game_javascript.py
	$(PYTHON) tests/check_projection_divide.py
	$(PYTHON) tests/check_game_collections.py
	$(PYTHON) tests/check_game_input.py
	$(PYTHON) tests/check_pointer_stall.py

.PHONY: verify-game-keys
verify-game-keys:
	mkdir -p $(BUILD)
	verilator --binary --timing -j 4 --Mdir $(BUILD)/keys_tb --top tb_game_keys board/jmr_c3_set2_decode.sv tests/tb_game_keys.sv
	$(BUILD)/keys_tb/Vtb_game_keys

.PHONY: verify-name-capacity
verify-name-capacity: sim
	$(PYTHON) tests/check_name_capacity.py
	$(PYTHON) tests/check_hud_storage.py

verify-cache:
	mkdir -p $(BUILD)
	verilator --binary --timing -j 4 --Mdir $(BUILD)/slot_tb --top tb_slot_cache -Wno-fatal rtl/engines/jmr_slot_cache.sv tests/tb_slot_cache.sv
	$(BUILD)/slot_tb/Vtb_slot_cache
	verilator --binary --timing -j 4 --Mdir $(BUILD)/array_tb --top tb_slot_cache -GWIDTH=64 -GOFFSET=3 -Wno-fatal rtl/engines/jmr_slot_cache.sv tests/tb_slot_cache.sv
	$(BUILD)/array_tb/Vtb_slot_cache

.PHONY: verify-ku5p verify-native verify-slot-cost
verify-ku5p:
	$(PYTHON) tests/check_ku5p_image.py

verify-native: sim
	$(PYTHON) tests/check_native_js_cpu.py
	$(PYTHON) tests/check_p800_heap_target.py

verify-slot-cost: sim
	$(PYTHON) tests/check_slot_cost.py

.PHONY: verify-reports verify-pointer
verify-pointer:
	mkdir -p $(BUILD)
	verilator --binary --timing -j 4 -Wno-fatal --Mdir $(BUILD)/pointer_tb --top tb_pointer_stall board/jmr_c3_reports.sv board/jmr_c3_set2_decode.sv board/jmr_c3_input.sv rtl/phys/jmr_pointer_accumulator.sv rtl/engines/jmr_mouse_events.sv tests/tb_pointer_stall.sv
	$(BUILD)/pointer_tb/Vtb_pointer_stall

verify-reports: verify-pointer
	mkdir -p $(BUILD)
	verilator --binary --timing -j 4 -Wno-fatal --Mdir $(BUILD)/reports_tb --top tb_c3_reports board/jmr_c3_reports.sv tests/tb_c3_reports.sv
	$(BUILD)/reports_tb/Vtb_c3_reports

.PHONY: verify-numbers
verify-numbers:
	mkdir -p $(BUILD)
	verilator --binary --timing -j 4 -Wno-fatal --Mdir $(BUILD)/num_tb --top tb_number_window rtl/engines/jmr_value.sv tests/tb_number_window.sv
	$(BUILD)/num_tb/Vtb_number_window

.PHONY: verify-recovery recovery check-bit update-fpga
verify-recovery:
	mkdir -p build/loader_sim
	verilator --cc --exe --build -j 4 --Mdir build/loader_sim --top loader -GWINDOW=40000 -GBEACON=5000 -GGAP=10000 recovery/loader.sv $(CURDIR)/tests/loader_model.cpp
	$(PYTHON) tests/check_recovery.py

recovery:
	mkdir -p build/loader
	cd build/loader && $(VIVADO) -mode batch -source ../../recovery/build.tcl

check-bit:
	$(PYTHON) tests/check_update_files.py
	$(PYTHON) tools/a200t_update.py check

update-fpga:
	$(PYTHON) tools/a200t_update.py update

.PHONY: package-800p
package-800p:
	$(PYTHON) tools/package_800p.py
