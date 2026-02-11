module spi_slave_mode0 (
    input  wire rst,
    input  wire clk,      // 100 MHz system clock
    input  wire sck,
    input  wire ss_n,
    input  wire mosi,
    output reg  [7:0] byte_data,
    output reg        byte_valid
);
    // 2-FF synchronizers
    reg sck_ff1, sck_ff2;
    reg ss_ff1,  ss_ff2;
    reg mosi_ff1, mosi_ff2;

    always @(posedge clk) begin
        sck_ff1  <= sck;   sck_ff2  <= sck_ff1;
        ss_ff1   <= ss_n;  ss_ff2   <= ss_ff1;
        mosi_ff1 <= mosi;  mosi_ff2 <= mosi_ff1;
    end

    wire sck_rise = (sck_ff1 && !sck_ff2);   // rising edge pulse (1 clk wide)
    wire ss_high  = ss_ff2;

    reg [2:0] bit_cnt = 3'd0;
    reg [7:0] shreg   = 8'd0;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            bit_cnt    <= 3'd0;
            shreg      <= 8'd0;
            byte_data  <= 8'd0;
            byte_valid <= 1'b0;
        end else begin
            byte_valid <= 1'b0;

            if (ss_high) begin
                bit_cnt <= 3'd0;
            end else if (sck_rise) begin
                shreg   <= {shreg[6:0], mosi_ff2};
                bit_cnt <= bit_cnt + 3'd1;

                if (bit_cnt == 3'd7) begin
                    byte_data  <= {shreg[6:0], mosi_ff2};
                    byte_valid <= 1'b1;
                end
            end
        end
    end
endmodule
