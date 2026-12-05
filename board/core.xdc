# Same area/timing split as the current Vision build.
set_property -quiet BLOCK_SYNTH.STRATEGY {PERFORMANCE_OPTIMIZED} [get_cells -quiet u_core/u_cons]
set_property -quiet BLOCK_SYNTH.STRATEGY {PERFORMANCE_OPTIMIZED} [get_cells -quiet u_core/u_toolbox]
set_property -quiet BLOCK_SYNTH.STRATEGY {PERFORMANCE_OPTIMIZED} [get_cells -quiet u_core/u_stor]

# Generated VM clock and held-audio constraints must be visible DURING
# synthesis, matching Vision, rather than only after netlist generation.
create_generated_clock -name vm_clk -edges {1 2 5} -source [get_pins u_core/g_vmclk_div.u_vm_bufgce/I] [get_pins u_core/g_vmclk_div.u_vm_bufgce/O]
# Audio uses the unchanged held-payload request/acknowledgement protocol.
set_false_path -to [get_pins -hier -regexp {sound/tgl_sync_reg\[0\]/D}]
set_false_path -to [get_pins -hier -regexp {.*u_exec64/snd_ack_sync_reg\[0\]/D}]
set_false_path -to [get_pins -hier -regexp {game_sync_reg\[0\]/D}]
set_false_path -to [get_pins -hier -regexp {audio_reset_reg\[0\]/D}]
set_false_path -to [get_pins -hier -regexp {audio_reset_reg\[[01]\]/CLR}]
set audio_payload [get_cells -hier -regexp {.*u_exec64/snd_(ch|freq|vol|frames|slide)_reg(\[[0-9]+\])?}]
set audio_capture [get_cells -hier -regexp {sound/(v(freq|vol|frames|slide|phase)|ph23_q)_reg.*}]
set audio_capture_pins [get_pins -of_objects $audio_capture -filter {REF_PIN_NAME == D || REF_PIN_NAME == CE || REF_PIN_NAME == R || REF_PIN_NAME == S}]
set_max_delay -datapath_only 82.000 -from $audio_payload -to $audio_capture_pins
set_false_path -to [get_pins -hier -regexp {game_sync_reg\[[01]\]/CLR}]

# F8 uses FT2232 TCK at up to 10 MHz. Only the two ownership flags cross.
# On UltraScale+, INTERNAL_TCK includes the falling-edge TDO register (UG570).
create_clock -name jtag_sd_clk -period 100.000 [get_pins sd_jtag/tap/INTERNAL_TCK]
set_input_delay -clock jtag_sd_clk -clock_fall -max 15.0 [get_pins sd_jtag/tap/INTERNAL_TDI]
set_input_delay -clock jtag_sd_clk -clock_fall -min 0.0 [get_pins sd_jtag/tap/INTERNAL_TDI]
set_false_path -to [get_pins -hier -regexp {.*sd_jtag/(request_sync|grant_sync)_reg\[0\]/D}]
# SPI gives the card a full TCK period from SCK rising to MISO sampling.
# Budget the FPGA input and output legs separately inside that period.
set_max_delay -datapath_only 20.000 -from [get_clocks jtag_sd_clk] -to [get_ports {SD_MOSI SD_SCK SD_CS_N}]
set_max_delay -datapath_only 20.000 -from [get_ports SD_MISO] -to [get_clocks jtag_sd_clk]

# PCM samples remain stable from one LRCLK edge to the next. Capture only
# after the synchronized update flag reaches the audio domain.
set_false_path -to [get_pins -hier -regexp {.*(pcm_frame_sync|pcm_sync)_reg\[0\]/D}]
set_max_delay -datapath_only 80.000 -from [get_cells -hier -regexp {.*media/pcm/mix_reg\[[0-9]+\]}] -to [get_cells -hier -regexp {sound/pcm_sample_reg\[[0-9]+\]}]
