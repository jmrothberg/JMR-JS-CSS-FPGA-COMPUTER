PYTHON ?= $(if $(wildcard .venv/bin/python),$(abspath .venv/bin/python),python3)
VIVADO ?= vivado
BUILD := build

.PHONY: verify-game-copy verify-device-compiler sim gui compare-cpu verify-display verify-vm disk audit documents synth display-fit verify-memory
sim:
	$(MAKE) -C sim sim_server_synth

gui: sim
	$(PYTHON) gui_jmr_js.py

compare-cpu: sim
	$(PYTHON) tests/compare_cpu.py

verify-vm: sim
	$(PYTHON) tests/check_vm.py

verify-display:
	mkdir -p $(BUILD)
	verilator --binary --timing -j 4 --Mdir $(BUILD)/display_tb --top tb_display rtl/engines/jmr_mini_fb.sv rtl/engines/jmr_fb_present.sv rtl/engines/ku5p_display_store.sv tests/tb_display.sv
	$(BUILD)/display_tb/Vtb_display
	verilator --binary --timing -j 4 --Mdir $(BUILD)/scan_tb --top tb_scanout -Wno-fatal rtl/engines/jmr_classic_ui_pkg.sv rtl/engines/jmr_fb_scanout.sv rtl/engines/ku5p_display_store.sv tests/tb_scanout.sv
	$(BUILD)/scan_tb/Vtb_scanout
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

display-fit:
	mkdir -p $(BUILD)
	cd $(BUILD) && $(VIVADO) -mode batch -source ../board/check_display_fit.tcl

verify-memory:
	@test -f "$(MEMORY_MODEL)" || (echo "Set MEMORY_MODEL to the S80KS5122 Verilog model"; exit 1)
	mkdir -p $(BUILD)
	cd $(BUILD) && $(VIVADO) -mode batch -source ../board/test_hyperram.tcl -tclargs "$(abspath $(MEMORY_MODEL))"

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

.PHONY: verify-jtag-sd
verify-jtag-sd:
	$(PYTHON) tests/check_jtag_card.py
	verilator --binary --timing -Wno-fatal --top tb_jtag_sd --Mdir $(BUILD)/jtag_sd_tb tests/tb_jtag_sd.sv board/jmr_jtag_sd.sv
	$(BUILD)/jtag_sd_tb/Vtb_jtag_sd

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

.PHONY: verify-game-keys
verify-game-keys:
	mkdir -p $(BUILD)
	verilator --binary --timing -j 4 --Mdir $(BUILD)/keys_tb --top tb_game_keys board/jmr_c3_set2_decode.sv tests/tb_game_keys.sv
	$(BUILD)/keys_tb/Vtb_game_keys

.PHONY: verify-name-capacity
verify-name-capacity: sim
	$(PYTHON) tests/check_name_capacity.py
	$(PYTHON) tests/check_hud_storage.py
