set_property PACKAGE_PIN AB7   [get_ports GTREFCLK224_P] ;# GT_REFCLK_224_P
set_property PACKAGE_PIN AB6   [get_ports GTREFCLK224_N] ;# GT_REFCLK_224_N
create_clock -period 8.000 -name ref224 [get_ports GTREFCLK224_P]

set_property PACKAGE_PIN AF14  [get_ports SYSTEM_RESET_N] ;# PERIPH_SYSTEM_RESET_N
set_property IOSTANDARD LVCMOS33 [get_ports SYSTEM_RESET_N]
set_property PACKAGE_PIN W13   [get_ports LED_COMPUTE_ACTIVE] ;# PERIPH_COMPUTE_ACTIVE
set_property IOSTANDARD LVCMOS33 [get_ports LED_COMPUTE_ACTIVE]
set_property DRIVE 8 [get_ports LED_COMPUTE_ACTIVE]
set_property SLEW SLOW [get_ports LED_COMPUTE_ACTIVE]
set_property PACKAGE_PIN G10   [get_ports LED_F1_READY] ;# PERIPH_F1_READY
set_property IOSTANDARD LVCMOS33 [get_ports LED_F1_READY]
set_property DRIVE 8 [get_ports LED_F1_READY]
set_property SLEW SLOW [get_ports LED_F1_READY]
set_property PACKAGE_PIN AF15  [get_ports LED_SYSTEM_FAULT] ;# PERIPH_SYSTEM_FAULT
set_property IOSTANDARD LVCMOS33 [get_ports LED_SYSTEM_FAULT]
set_property DRIVE 8 [get_ports LED_SYSTEM_FAULT]
set_property SLEW SLOW [get_ports LED_SYSTEM_FAULT]
set_false_path -from [get_ports {SYSTEM_RESET_N}]
set_false_path -to [get_ports {LED_*}]
set_property CONFIG_VOLTAGE 1.8 [current_design]
set_property CFGBVS GND [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE 51.0 [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property BITSTREAM.CONFIG.SPI_32BIT_ADDR YES [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
set_property BITSTREAM.CONFIG.UNUSEDPIN PULLNONE [current_design]

set_property PACKAGE_PIN W15   [get_ports HDMI_CLK] ;# PERIPH_F1_HDMI_CLK
set_property IOSTANDARD LVCMOS33 [get_ports HDMI_CLK]
set_property DRIVE 8 [get_ports HDMI_CLK]
set_property SLEW SLOW [get_ports HDMI_CLK]
set_property PACKAGE_PIN Y16   [get_ports HDMI_SCL] ;# PERIPH_HDMI_CTL_SCL
set_property IOSTANDARD LVCMOS33 [get_ports HDMI_SCL]
set_property DRIVE 8 [get_ports HDMI_SCL]
set_property SLEW SLOW [get_ports HDMI_SCL]
set_property PACKAGE_PIN W16   [get_ports HDMI_SDA] ;# PERIPH_HDMI_CTL_SDA
set_property IOSTANDARD LVCMOS33 [get_ports HDMI_SDA]
set_property DRIVE 8 [get_ports HDMI_SDA]
set_property SLEW SLOW [get_ports HDMI_SDA]
set_property PACKAGE_PIN AB14  [get_ports HDMI_HPD] ;# PERIPH_HDMI_HPD_3V3
set_property IOSTANDARD LVCMOS33 [get_ports HDMI_HPD]
set_property PACKAGE_PIN AB15  [get_ports HDMI_PD] ;# PERIPH_HDMI_PD
set_property IOSTANDARD LVCMOS33 [get_ports HDMI_PD]
set_property DRIVE 8 [get_ports HDMI_PD]
set_property SLEW SLOW [get_ports HDMI_PD]
set_property PACKAGE_PIN W14   [get_ports HDMI_BCLK] ;# PERIPH_HDMI_BCLK
set_property IOSTANDARD LVCMOS33 [get_ports HDMI_BCLK]
set_property DRIVE 8 [get_ports HDMI_BCLK]
set_property SLEW SLOW [get_ports HDMI_BCLK]
set_property PACKAGE_PIN Y15   [get_ports HDMI_LRCLK] ;# PERIPH_HDMI_LRCLK
set_property IOSTANDARD LVCMOS33 [get_ports HDMI_LRCLK]
set_property DRIVE 8 [get_ports HDMI_LRCLK]
set_property SLEW SLOW [get_ports HDMI_LRCLK]
set_property PACKAGE_PIN AA14  [get_ports HDMI_I2S] ;# PERIPH_HDMI_I2S
set_property IOSTANDARD LVCMOS33 [get_ports HDMI_I2S]
set_property DRIVE 8 [get_ports HDMI_I2S]
set_property SLEW SLOW [get_ports HDMI_I2S]
set_property PACKAGE_PIN D11   [get_ports VGA_HSYNC] ;# PERIPH_VGA_HSYNC
set_property IOSTANDARD LVCMOS33 [get_ports VGA_HSYNC]
set_property DRIVE 8 [get_ports VGA_HSYNC]
set_property SLEW SLOW [get_ports VGA_HSYNC]
set_property PACKAGE_PIN G9    [get_ports VGA_VSYNC] ;# PERIPH_VGA_VSYNC
set_property IOSTANDARD LVCMOS33 [get_ports VGA_VSYNC]
set_property DRIVE 8 [get_ports VGA_VSYNC]
set_property SLEW SLOW [get_ports VGA_VSYNC]
set_property PACKAGE_PIN A9    [get_ports VGA_DE] ;# PERIPH_VGA_DE
set_property IOSTANDARD LVCMOS33 [get_ports VGA_DE]
set_property DRIVE 8 [get_ports VGA_DE]
set_property SLEW SLOW [get_ports VGA_DE]
set_property PACKAGE_PIN Y13   [get_ports LED_F1_DDR_READY] ;# PERIPH_F1_DDR_READY
set_property IOSTANDARD LVCMOS33 [get_ports LED_F1_DDR_READY]
set_property DRIVE 8 [get_ports LED_F1_DDR_READY]
set_property SLEW SLOW [get_ports LED_F1_DDR_READY]
set_property PACKAGE_PIN E10   [get_ports VGA_R0] ;# PERIPH_VGA_R0
set_property IOSTANDARD LVCMOS33 [get_ports VGA_R0]
set_property DRIVE 8 [get_ports VGA_R0]
set_property SLEW SLOW [get_ports VGA_R0]
set_property PACKAGE_PIN E11   [get_ports VGA_R1] ;# PERIPH_VGA_R1
set_property IOSTANDARD LVCMOS33 [get_ports VGA_R1]
set_property DRIVE 8 [get_ports VGA_R1]
set_property SLEW SLOW [get_ports VGA_R1]
set_property PACKAGE_PIN F9    [get_ports VGA_R2] ;# PERIPH_VGA_R2
set_property IOSTANDARD LVCMOS33 [get_ports VGA_R2]
set_property DRIVE 8 [get_ports VGA_R2]
set_property SLEW SLOW [get_ports VGA_R2]
set_property PACKAGE_PIN F10   [get_ports VGA_R3] ;# PERIPH_VGA_R3
set_property IOSTANDARD LVCMOS33 [get_ports VGA_R3]
set_property DRIVE 8 [get_ports VGA_R3]
set_property SLEW SLOW [get_ports VGA_R3]
set_property PACKAGE_PIN B9    [get_ports VGA_G0] ;# PERIPH_VGA_G0
set_property IOSTANDARD LVCMOS33 [get_ports VGA_G0]
set_property DRIVE 8 [get_ports VGA_G0]
set_property SLEW SLOW [get_ports VGA_G0]
set_property PACKAGE_PIN C9    [get_ports VGA_G1] ;# PERIPH_VGA_G1
set_property IOSTANDARD LVCMOS33 [get_ports VGA_G1]
set_property DRIVE 8 [get_ports VGA_G1]
set_property SLEW SLOW [get_ports VGA_G1]
set_property PACKAGE_PIN D9    [get_ports VGA_G2] ;# PERIPH_VGA_G2
set_property IOSTANDARD LVCMOS33 [get_ports VGA_G2]
set_property DRIVE 8 [get_ports VGA_G2]
set_property SLEW SLOW [get_ports VGA_G2]
set_property PACKAGE_PIN D10   [get_ports VGA_G3] ;# PERIPH_VGA_G3
set_property IOSTANDARD LVCMOS33 [get_ports VGA_G3]
set_property DRIVE 8 [get_ports VGA_G3]
set_property SLEW SLOW [get_ports VGA_G3]
set_property PACKAGE_PIN B11   [get_ports VGA_B0] ;# PERIPH_VGA_B0
set_property IOSTANDARD LVCMOS33 [get_ports VGA_B0]
set_property DRIVE 8 [get_ports VGA_B0]
set_property SLEW SLOW [get_ports VGA_B0]
set_property PACKAGE_PIN C11   [get_ports VGA_B1] ;# PERIPH_VGA_B1
set_property IOSTANDARD LVCMOS33 [get_ports VGA_B1]
set_property DRIVE 8 [get_ports VGA_B1]
set_property SLEW SLOW [get_ports VGA_B1]
set_property PACKAGE_PIN A10   [get_ports VGA_B2] ;# PERIPH_VGA_B2
set_property IOSTANDARD LVCMOS33 [get_ports VGA_B2]
set_property DRIVE 8 [get_ports VGA_B2]
set_property SLEW SLOW [get_ports VGA_B2]
set_property PACKAGE_PIN B10   [get_ports VGA_B3] ;# PERIPH_VGA_B3
set_property IOSTANDARD LVCMOS33 [get_ports VGA_B3]
set_property DRIVE 8 [get_ports VGA_B3]
set_property SLEW SLOW [get_ports VGA_B3]
set_property PACKAGE_PIN AD14 [get_ports KB_HOST_RX]
set_property IOSTANDARD LVCMOS33 [get_ports KB_HOST_RX]
set_false_path -from [get_ports {KB_HOST_RX HDMI_HPD HDMI_SCL HDMI_SDA}]
set_false_path -to [get_ports {HDMI_SCL HDMI_SDA HDMI_BCLK HDMI_LRCLK HDMI_I2S HDMI_PD}]


set_property PACKAGE_PIN AA13  [get_ports CONSOLE_TX] ;# PERIPH_F1_CONSOLE_TX
set_property IOSTANDARD LVCMOS33 [get_ports CONSOLE_TX]
set_property DRIVE 8 [get_ports CONSOLE_TX]
set_property SLEW SLOW [get_ports CONSOLE_TX]
set_property PACKAGE_PIN AE13  [get_ports SD_SCK] ;# PERIPH_SD_SCK
set_property IOSTANDARD LVCMOS33 [get_ports SD_SCK]
set_property DRIVE 8 [get_ports SD_SCK]
set_property SLEW SLOW [get_ports SD_SCK]
set_property PACKAGE_PIN AF13  [get_ports SD_MOSI] ;# PERIPH_SD_MOSI
set_property IOSTANDARD LVCMOS33 [get_ports SD_MOSI]
set_property DRIVE 8 [get_ports SD_MOSI]
set_property SLEW SLOW [get_ports SD_MOSI]
set_property PACKAGE_PIN AE15  [get_ports SD_CS_N] ;# PERIPH_SD_CS_N
set_property IOSTANDARD LVCMOS33 [get_ports SD_CS_N]
set_property DRIVE 8 [get_ports SD_CS_N]
set_property SLEW SLOW [get_ports SD_CS_N]
set_property PACKAGE_PIN AD15 [get_ports SD_MISO]
set_property IOSTANDARD LVCMOS33 [get_ports SD_MISO]
set_property PACKAGE_PIN AF22 [get_ports {HRAM_DQ[0]}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_DQ[0]}]
set_property PACKAGE_PIN AC18 [get_ports {HRAM_DQ[1]}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_DQ[1]}]
set_property PACKAGE_PIN AD18 [get_ports {HRAM_DQ[2]}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_DQ[2]}]
set_property PACKAGE_PIN AC23 [get_ports {HRAM_DQ[3]}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_DQ[3]}]
set_property PACKAGE_PIN AE23 [get_ports {HRAM_DQ[4]}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_DQ[4]}]
set_property PACKAGE_PIN AE25 [get_ports {HRAM_DQ[5]}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_DQ[5]}]
set_property PACKAGE_PIN AD26 [get_ports {HRAM_DQ[6]}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_DQ[6]}]
set_property PACKAGE_PIN AF25 [get_ports {HRAM_DQ[7]}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_DQ[7]}]
set_property PACKAGE_PIN AC19 [get_ports {HRAM_RWDS}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_RWDS}]
set_property PACKAGE_PIN AF24 [get_ports {HRAM_CK}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_CK}]
set_property PACKAGE_PIN AE18 [get_ports {HRAM_CS_N}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_CS_N}]
set_property PACKAGE_PIN AE17 [get_ports {HRAM_RESET_N}]
set_property IOSTANDARD LVCMOS18 [get_ports {HRAM_RESET_N}]
