// Reference FIFO keeps the oldest byte at the bottom of a shift register.
// Its acceptance decisions depend only on its own occupancy.
reg [2:0] used;
reg [31:0] model;
wire put = push && used < 4;
wire get = pop && used != 0;
wire [2:0] kept = used - get;
always @(posedge clk) begin
    if (clear) begin
        used <= 0;
        model <= 0;
    end else begin
        used <= kept + put;
        model <= (get ? model >> 8 : model) |
                 (put ? {24'd0,data_in} << (8*kept) : 32'b0);
    end
end

always @* if (!$initstate) begin
    assert(used <= 4);
    assert(wr - rd == used);
    assert(empty == (used == 0));
    assert(full == (used == 4));
    assert(head == model[7:0]);
end

// Relate every occupied position to the circular storage so that induction
// also covers arbitrary stalls before a queued byte reaches the head.
genvar i;
generate for (i=0;i<4;i=i+1) begin : check_slots
    wire [1:0] slot = rd[1:0] + i[1:0];
    always @* if (!$initstate) begin
        if (i < used)
            assert(slots[slot] == model[8*i+:8]);
        else
            assert(model[8*i+:8] == 0);
    end
end endgenerate
