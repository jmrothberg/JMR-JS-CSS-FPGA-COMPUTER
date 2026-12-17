// Pin-level SPI NOR for the D2-A1 loader. Each input line is a hex UART
// frame or a model control. Reset the controller without erasing the chip.
#include "Vloader.h"
#include <cassert>
#include <cstdio>
#include <iostream>
#include <string>
#include <vector>
#include <cstdint>
using namespace std;
static Vloader dut;
static vector<uint8_t> flash(1<<24,255);
static uint32_t addr, start, jedec=0xef4018;
static int op, bits, byte_count, busy;
static uint8_t serial, reply;
static bool enabled;
static string tx;
static void step(int rx=-1) {
    bool cs=dut.cs_n, sck=dut.sck;
    int mosi=dut.mosi;
    dut.rx_valid=rx>=0; dut.rx=rx;
    dut.tx_busy=dut.tx_strobe;
    dut.clk=0; dut.eval(); dut.clk=1; dut.eval();
    if(dut.tx_strobe) {
        char s[4]; snprintf(s,sizeof s,"%02x",dut.tx); tx+=s;
    }
    if(!dut.reset_n) return;
    if(cs && !dut.cs_n) {
        byte_count=bits=op=addr=reply=serial=0;
    }
    if(!cs && !sck && dut.sck) {
        dut.miso=(reply>>(7-bits))&1;
        serial=(serial<<1)|mosi;
        if(++bits==8) {
            bits=0; ++byte_count;
            if(byte_count==1) {
                op=serial;
                assert(op==3 || op==2 || op==6 || op==5 || op==0xd8 || op==0x9f);
                if(op==5) {reply=busy>0; if(busy) --busy;}
            }
            if(op==0x9f && byte_count<4) reply=jedec>>(8*(3-byte_count));
            if(op==3 || op==2 || op==0xd8) {
                if(byte_count>1 && byte_count<=4) addr=(addr<<8)|serial;
                if(byte_count==4) {
                    start=addr;
                    if(op!=3) {
                        assert(enabled && addr>=0x200000 && !(addr&255));
                        if(dut.active_valid) {
                            assert((addr>=0x900000)!=(dut.boot_addr>=0x900000));
                        }
                    }
                }
                if(op==3 && byte_count>=4) reply=flash.at(addr++);
                if(op==2 && byte_count>4) {
                    assert(byte_count<=260);
                    flash.at(addr++)&=serial;
                }
            }
        }
    }
    if(!cs && dut.cs_n) {
        assert(bits==0);
        if(op==6) enabled=true;
        if(op==0xd8) {
            assert(!(start&65535) && byte_count==4);
            fill_n(flash.begin()+start,65536,255);
        }
        if(op==2 || op==0xd8) {enabled=false; busy=3;}
    }
}
int main() {
    string line;
    while(getline(cin,line)) {
        tx.clear();
        if(line=="reset" || line=="unknown") {
            jedec=line=="unknown"?0x010203:0xef4018;
            dut.reset_n=0; step();step();dut.reset_n=1;
        } else if(line[0]=='!') {
            flash.at(stoul(line.substr(1),nullptr,16))^=1;
        } else if(line=="auto") {
            for(int i=0;i<1000000 && !dut.boot;i++) step();
            assert(dut.boot); cout<<hex<<dut.boot_addr<<endl; continue;
        } else {
            for(size_t i=0;i<line.size();i+=2) {
                step(stoi(line.substr(i,2),nullptr,16)); step();
            }
        }
        for(int i=0;i<20000000 && tx.size()<56;i++) step();
        assert(tx.size()==56);
        for(int i=0;i<6;i++) step();
        cout<<tx<<endl;
    }
}
