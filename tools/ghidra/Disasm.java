// Print disassembly of the function(s) containing the given addresses.
//   ... -postScript Disasm.java <out_file> <hexaddr> [...]
//@category MMX8

import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.Function;
import ghidra.program.model.listing.Instruction;
import ghidra.program.model.listing.InstructionIterator;

import java.io.File;
import java.io.PrintWriter;

public class Disasm extends GhidraScript {
    @Override
    protected void run() throws Exception {
        String[] args = getScriptArgs();
        try (PrintWriter w = new PrintWriter(new File(args[0]))) {
            for (int i = 1; i < args.length; i++) {
                Function f = getFunctionContaining(toAddr(Long.parseLong(args[i], 16)));
                if (f == null) { w.println("no function at " + args[i]); continue; }
                w.printf("== %s @ %s%n", f.getName(), f.getEntryPoint());
                InstructionIterator it = currentProgram.getListing().getInstructions(f.getBody(), true);
                while (it.hasNext()) {
                    Instruction ins = it.next();
                    w.printf("%s  %08x  %s%n", ins.getAddress(),
                            ins.getBytes().length == 4 ? java.nio.ByteBuffer.wrap(ins.getBytes())
                                    .order(java.nio.ByteOrder.LITTLE_ENDIAN).getInt() : 0, ins);
                }
            }
        }
    }
}
