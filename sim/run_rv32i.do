transcript on

if {[file exists "rtl/rv32i_pkg.sv"]} {
    set BASE "."
} elseif {[file exists "../rtl/rv32i_pkg.sv"]} {
    set BASE ".."
} elseif {[file exists "RV32I_P3070/rtl/rv32i_pkg.sv"]} {
    set BASE "RV32I_P3070"
} else {
    error "Cannot locate RV32I_P3070 RTL sources. Run this script from the project root, sim directory, or parent directory."
}

set WORK_DIR "$BASE/sim/rtl_work"

if {[file exists $WORK_DIR]} {
    vdel -lib $WORK_DIR -all
}
vlib $WORK_DIR
vmap work $WORK_DIR
vmap rtl_work $WORK_DIR

vlog -sv -work work +incdir+$BASE/rtl $BASE/rtl/rv32i_pkg.sv
vlog -sv -work work +incdir+$BASE/rtl $BASE/rtl/regfile.sv
vlog -sv -work work +incdir+$BASE/rtl $BASE/rtl/alu.sv
vlog -sv -work work +incdir+$BASE/rtl $BASE/rtl/controlpath.sv
vlog -sv -work work +incdir+$BASE/rtl $BASE/rtl/datapath.sv
vlog -sv -work work +incdir+$BASE/rtl $BASE/rtl/rv32i_top.sv
vlog -sv -work work +incdir+$BASE/rtl +incdir+$BASE/sim $BASE/sim/tb_rv32i.sv

if {![info exists HEX_FILE]} {
    set HEX_FILE "$BASE/asm/smoke_test.hex"
}
if {![info exists EXPECT_X1]} {
    set EXPECT_X1 "00000010"
}
if {![info exists EXPECT_X2]} {
    set EXPECT_X2 "0000003a"
}
if {![info exists EXPECT_X3]} {
    set EXPECT_X3 "00000000"
}

vsim -t 1ps -novopt -L rtl_work -L work tb_rv32i +HEX=$HEX_FILE +EXPECT=1 +EXPECT_X1=$EXPECT_X1 +EXPECT_X2=$EXPECT_X2 +EXPECT_X3=$EXPECT_X3
run -all
quit -f
