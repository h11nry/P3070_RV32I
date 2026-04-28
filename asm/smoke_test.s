    # RV32I_P3070 smoke test
    # x2 = 42 + 16 = 58

    addi x2, x0, 42
    addi x1, x0, 16
    add  x2, x2, x1
    ebreak
