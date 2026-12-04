module madeline (        // Modified ADEL with
    input clk, nrst,     // Integrated memory and
    input [15:0] inst,   // New 
    output reg [7:0] pc  // Encodings
);
reg [3:0][7:0] rf;
reg [7:0] dm [0:255];
wire [1:0] opc, dst, src1;
wire w, rs;
wire memop = w & rs & inst[7], jump = !w & !rs & (|dst);
wire [7:0] imm;
wire [7:0] npc = pc+1, addr = opc[1] ? {inst[8],inst[6:0]} :
                              rf[src1] + {inst[6],inst[6:0]};
wire signed [7:0] a = rf[src1], b = rs ? rf[dst] : 8'sd0;
wire [3:0] br = {a>b, a<b, a!=b, a==b};
wire [7:0] x = rs ? rf[imm[1:0]] : imm;
wire [7:0] y = opc==0 ? a+x : opc==1 ? a^x :
               opc==2 ? ~(a&x) : a>>x[2:0];
assign {w, opc, rs, dst, src1, imm} = inst;

always @(posedge clk or negedge nrst)
    if (!nrst) begin pc<=0; rf<=0; end
    else begin
        pc <= jump && dst!=1 ? a+imm :
              jump || (!w && br[opc]) ? pc+imm : npc;
        if (jump && dst[0]) rf[opc] <= npc;
        else if (memop && opc[0]) dm[addr] <= rf[dst];
        else if (w) rf[dst] <= memop ? dm[addr] : y;
    end
endmodule
