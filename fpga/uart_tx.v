module uart_tx #(
    parameter integer CLK_HZ = 100_000_000,
    parameter integer BAUD   = 115200
)(
    input  wire rst,
    input  wire clk,
    input  wire tx_start,
    input  wire [7:0] tx_byte,
    output reg  tx,
    output reg  tx_busy
);
    localparam integer CLKS_PER_BIT = CLK_HZ / BAUD;

    reg [15:0] clk_cnt = 16'd0;
    reg [3:0]  bit_idx = 4'd0;
    reg [9:0]  shreg   = 10'b1111111111;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            tx      <= 1'b1;
            tx_busy <= 1'b0;
            clk_cnt <= 16'd0;
            bit_idx <= 4'd0;
            shreg   <= 10'b1111111111;
        end else begin
            if (!tx_busy) begin
                tx <= 1'b1;
                if (tx_start) begin
                    // frame: start(0), 8 data bits (LSB first), stop(1)
                    shreg   <= {1'b1, tx_byte, 1'b0};
                    tx_busy <= 1'b1;
                    clk_cnt <= 16'd0;
                    bit_idx <= 4'd0;
                end
            end else begin
                if (clk_cnt == CLKS_PER_BIT-1) begin
                    clk_cnt <= 16'd0;
                    tx      <= shreg[0];
                    shreg   <= {1'b1, shreg[9:1]};
                    bit_idx <= bit_idx + 4'd1;

                    if (bit_idx == 4'd9) begin
                        tx_busy <= 1'b0;
                        tx <= 1'b1;
                    end
                end else begin
                    clk_cnt <= clk_cnt + 16'd1;
                end
            end
        end
    end
endmodule
