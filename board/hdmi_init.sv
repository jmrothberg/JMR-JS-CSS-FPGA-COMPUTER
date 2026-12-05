// V2-only HDMI bring-up controller. I2C open-drain, 97.66 kHz at 25 MHz.
// Register sequence is a review candidate until register/EDID validation completes.
module hdmi_init #(
 parameter integer START_TICKS=6250000,
 parameter integer QUARTER_TICKS=64
)(input wire clk25,reset_n,hpd,input wire scl_i,sda_i,
 output reg scl_low,sda_low,output reg ready);
 reg [1:0] hp=0;
 always @(posedge clk25) hp<={hp[0],hpd};
 reg [22:0] delay=0;
 reg [6:0] divider=0;
 reg [3:0] state=0;
 reg [1:0] phase=0;
 reg [4:0] bit_index=0;
 reg [1:0] byte_index=0;
 reg [5:0] index=0;
 reg [23:0] shift=0;
 reg nack=0;
 (* rom_style="block" *) reg [15:0] rom[0:63];
 initial begin
  $readmemh("hdmi_registers.hex",rom);
 end
 reg [15:0] rom_word;
 always @(posedge clk25) rom_word<=rom[index];
 wire [23:0] next_word={8'h72,rom_word};
 localparam integer COUNT=39;
 always @(posedge clk25)begin
  if(!reset_n || !hp[1])begin
   delay<=0;divider<=0;state<=0;phase<=0;bit_index<=0;byte_index<=0;index<=0;shift<=0;nack<=0;ready<=0;scl_low<=0;sda_low<=0;
  end else if(state==0)begin
   scl_low<=0;sda_low<=0;ready<=0;
   if(delay==START_TICKS-1)begin delay<=0;state<=1;end else delay<=delay+1;
  end else if(state==9)begin ready<=1;scl_low<=0;sda_low<=0;end
  else if(divider!=QUARTER_TICKS-1)divider<=divider+1;
  else begin
   divider<=0;
   case(state)
    1:begin // Start only after both bus lines are released.
     if(scl_i && sda_i)begin sda_low<=1;shift<=next_word;bit_index<=0;byte_index<=0;nack<=0;state<=2;end
     else begin state<=0;index<=0;end
    end
    2:begin scl_low<=1;phase<=0;state<=3;end
    3:case(phase)
     0:begin sda_low<=~shift[23];phase<=1;end
     1:begin scl_low<=0;phase<=2;end
     2:if(scl_i)phase<=3; // clock stretching: do not sample while clock is low
     3:begin
      scl_low<=1;shift<={shift[22:0],1'b0};phase<=0;
      if(bit_index==7)begin bit_index<=0;state<=4;end else bit_index<=bit_index+1;
     end
    endcase
    4:case(phase)
     0:begin sda_low<=0;phase<=1;end
     1:begin scl_low<=0;phase<=2;end
     2:if(scl_i)begin nack<=sda_i;phase<=3;end
     3:begin
      scl_low<=1;phase<=0;
      if(nack || byte_index==2)state<=5;
      else begin byte_index<=byte_index+1;state<=3;end
     end
    endcase
    5:begin sda_low<=1;state<=6;end
    6:begin scl_low<=0;state<=7;end
    7:if(scl_i)begin sda_low<=0;state<=8;end
    8:begin
     if(nack)begin index<=0;state<=0;end
     else if(index==COUNT-1)state<=9;
     else begin index<=index+1;state<=1;end
    end
    default:begin state<=0;index<=0;end
   endcase
  end
 end
endmodule
