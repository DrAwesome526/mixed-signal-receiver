module dsp_dcblock_ma16 (
    input  wire rst,
    input  wire clk,
    input  wire in_valid,
    input  wire [15:0] in_u16,      // ADC sample in low 10 bits

    output reg  out_valid,
    output reg  [15:0] out_u16
);

    // --------------------------------------------------
    // Convert ADC unsigned (0..1023) -> signed centered
    // --------------------------------------------------

    wire [9:0] adc_u10 = in_u16[9:0];
    wire signed [11:0] x = $signed({1'b0, adc_u10}) - 12'sd512;


    // --------------------------------------------------
    // DC Blocker
    // y[n] = x[n] - x[n-1] + a*y[n-1]
    // a ≈ 0.995 -> Q1.15 = 32604
    // --------------------------------------------------

    parameter signed [15:0] A_Q15 = 16'sd32604;

    reg signed [11:0] x_prev;
    reg signed [23:0] y_prev;
    reg signed [23:0] y;


    // --------------------------------------------------
    // 16-sample Moving Average (Low-Pass FIR)
    // --------------------------------------------------

    reg signed [23:0] hist [0:15];
    reg [3:0] idx;
    reg signed [27:0] sum;

    integer i;


    // --------------------------------------------------
    // Clamp function (signed -> unsigned 10 bit)
    // --------------------------------------------------

    function [9:0] clamp_u10;
        input signed [23:0] val_signed;
        reg signed [23:0] tmp;
    begin
        tmp = val_signed + 24'sd512;

        if (tmp < 0)
            clamp_u10 = 10'd0;
        else if (tmp > 24'sd1023)
            clamp_u10 = 10'd1023;
        else
            clamp_u10 = tmp[9:0];
    end
    endfunction


    // --------------------------------------------------
    // Main DSP Logic
    // --------------------------------------------------

    always @(posedge clk or posedge rst) begin
        if (rst) begin

            x_prev   <= 12'sd0;
            y_prev   <= 24'sd0;
            y        <= 24'sd0;

            idx      <= 4'd0;
            sum      <= 28'sd0;

            out_valid <= 1'b0;
            out_u16   <= 16'd0;

            for (i = 0; i < 16; i = i + 1)
                hist[i] <= 24'sd0;

        end else begin

            out_valid <= 1'b0;

            if (in_valid) begin

                // ---------- DC Blocker ----------
                y <= $signed({{12{x[11]}}, x}) -
                     $signed({{12{x_prev[11]}}, x_prev}) +
                     ($signed(A_Q15) * $signed(y_prev) >>> 15);

                x_prev <= x;


                // ---------- Moving Average ----------
                sum <= sum - hist[idx] + y;

                hist[idx] <= y;
                idx <= idx + 4'd1;

                y_prev <= y;


                // ---------- Output ----------
                out_u16 <= {6'd0, clamp_u10(sum >>> 4)};
                out_valid <= 1'b1;

            end
        end
    end

endmodule
