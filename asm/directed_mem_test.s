    # RV32I_P3070 directed memory/sign-extension test
    # Expected final values:
    #   x1 = 0xffffffff
    #   x2 = 0xffffffff  # LB sign-extends 0xff
    #   x3 = 0x000000ff  # LBU zero-extends 0xff

    addi x10, x0, 0x100
    addi x1,  x0, -1
    sw   x1,  0(x10)
    lb   x2,  0(x10)
    lbu  x3,  0(x10)
    lh   x4,  0(x10)
    lhu  x5,  0(x10)
    ebreak
