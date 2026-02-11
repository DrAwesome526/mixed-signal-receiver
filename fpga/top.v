module top (
    input  wire clk,        // 100 MHz Basys 3 clock
    input  wire btnC,       // reset button (active high)

    // SPI from Arduino (Mode 0): SS active-low, sample MOSI on SCK rising edge
    input  wire spi_mosi,
    input  wire spi_sck,
    input  wire spi_ss,

    // UART back to Arduino (FPGA -> Arduino D8)
    output wire fpga_tx,

    output wire [15:0] led
);

    // ---------------- Reset ----------------
    wire rst = btnC;

    // ---------------- SPI byte receiver (runs on clk, edge-detects sck) ----------------
    wire [7:0] spi_byte;
    wire       spi_byte_valid;

    spi_slave_mode0 u_spi (
        .rst(rst),
        .clk(clk),
        .sck(spi_sck),
        .ss_n(spi_ss),
        .mosi(spi_mosi),
        .byte_data(spi_byte),
        .byte_valid(spi_byte_valid)
    );

    // ---------------- Frame decoder: A5 LSB MSB ----------------
    localparam [7:0] SPI_SYNC = 8'hA5;

    reg [1:0]  fr_state;
    reg [7:0]  lsb_reg;
    reg [15:0] sample_raw16;
    reg        sample_valid;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            fr_state     <= 2'd0;
            lsb_reg      <= 8'd0;
            sample_raw16 <= 16'd0;
            sample_valid <= 1'b0;
        end else begin
            sample_valid <= 1'b0;

            if (spi_byte_valid) begin
                case (fr_state)
                    2'd0: begin
                        if (spi_byte == SPI_SYNC)
                            fr_state <= 2'd1;
                    end

                    2'd1: begin
                        lsb_reg  <= spi_byte;
                        fr_state <= 2'd2;
                    end

                    2'd2: begin
                        sample_raw16 <= {spi_byte, lsb_reg}; // MSB, LSB
                        sample_valid <= 1'b1;
                        fr_state <= 2'd0;
                    end

                    default: fr_state <= 2'd0;
                endcase
            end
        end
    end

    // ---------------- DSP (runs on clk) ----------------
    wire [15:0] dsp_out16;
    wire        dsp_out_valid;

    dsp_dcblock_ma16 u_dsp (
        .rst(rst),
        .clk(clk),
        .in_valid(sample_valid),
        .in_u16(sample_raw16),
        .out_valid(dsp_out_valid),
        .out_u16(dsp_out16)
    );

    // ---------------- UART transmitter ----------------
    localparam [7:0] UART_SYNC = 8'h5A;

    reg [1:0] tx_state;
    reg [7:0] tx_byte;
    reg       tx_start;

    wire tx_busy;

    uart_tx #(
        .CLK_HZ(100_000_000),
        .BAUD(115200)
    ) u_uart (
        .rst(rst),
        .clk(clk),
        .tx_start(tx_start),
        .tx_byte(tx_byte),
        .tx(fpga_tx),
        .tx_busy(tx_busy)
    );

    // Hold latest DSP output while we send 3 bytes
    reg [15:0] dsp_hold;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            tx_state <= 2'd0;
            tx_byte  <= 8'd0;
            tx_start <= 1'b0;
            dsp_hold <= 16'd0;
        end else begin
            tx_start <= 1'b0;

            case (tx_state)
                // Wait for a DSP output and UART not busy
                2'd0: begin
                    if (dsp_out_valid && !tx_busy) begin
                        dsp_hold <= dsp_out16;
                        tx_state <= 2'd1;
                    end
                end

                // Send sync byte
                2'd1: begin
                    if (!tx_busy) begin
                        tx_byte  <= UART_SYNC;
                        tx_start <= 1'b1;
                        tx_state <= 2'd2;
                    end
                end

                // Send LSB
                2'd2: begin
                    if (!tx_busy) begin
                        tx_byte  <= dsp_hold[7:0];
                        tx_start <= 1'b1;
                        tx_state <= 2'd3;
                    end
                end

                // Send MSB
                2'd3: begin
                    if (!tx_busy) begin
                        tx_byte  <= dsp_hold[15:8];
                        tx_start <= 1'b1;
                        tx_state <= 2'd0;
                    end
                end

                default: tx_state <= 2'd0;
            endcase
        end
    end

    // ---------------- LEDs (debug) ----------------
    // led0: framing active
    // led1: spi_byte_valid pulses (may flicker too fast to see)
    // led2: sample_valid pulses
    // led3: dsp_out_valid pulses
    // led4: uart busy
    assign led[0] = (fr_state != 2'd0);
    assign led[1] = spi_byte_valid;
    assign led[2] = sample_valid;
    assign led[3] = dsp_out_valid;
    assign led[4] = tx_busy;
    assign led[15:5] = 11'd0;

endmodule
