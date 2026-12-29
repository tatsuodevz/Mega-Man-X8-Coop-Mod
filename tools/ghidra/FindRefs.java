// List code references into address ranges and decompile the referencing functions.
// Headless usage:
//   analyzeHeadless <proj_dir> <proj> -process SLES_529.88 -noanalysis \
//     -scriptPath tools/ghidra -postScript FindRefs.java <out_dir> <lo:hi> [<lo:hi> ...]
// Ranges are hex EE addresses, e.g. 633e00:634100. Output: <out_dir>/refs.txt and one
// <func>.c per referencing function.
//@category MMX8

import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.Address;
import ghidra.program.model.listing.Function;
import ghidra.program.model.symbol.Reference;
import ghidra.program.model.symbol.ReferenceIterator;

import java.io.File;
import java.io.PrintWriter;
import java.nio.file.Files;
import java.util.LinkedHashSet;
import java.util.Set;

public class FindRefs extends GhidraScript {
    @Override
    protected void run() throws Exception {
        String[] args = getScriptArgs();
        File out = new File(args[0]);
        out.mkdirs();
        Set<Function> funcs = new LinkedHashSet<>();
        try (PrintWriter w = new PrintWriter(new File(out, "refs.txt"))) {
            for (int i = 1; i < args.length; i++) {
                String[] lh = args[i].split(":");
                long lo = Long.parseLong(lh[0], 16), hi = Long.parseLong(lh[1], 16);
                w.printf("== range %x..%x%n", lo, hi);
                for (long a = lo; a < hi; a++) {
                    Address addr = toAddr(a);
                    ReferenceIterator it = currentProgram.getReferenceManager().getReferencesTo(addr);
                    while (it.hasNext()) {
                        Reference r = it.next();
                        Address from = r.getFromAddress();
                        Function f = getFunctionContaining(from);
                        w.printf("%x <- %s %s in %s%n", a, from, r.getReferenceType(),
                                f == null ? "?" : f.getName() + "@" + f.getEntryPoint());
                        if (f != null) funcs.add(f);
                    }
                }
            }
        }
        DecompInterface d = new DecompInterface();
        d.openProgram(currentProgram);
        for (Function f : funcs) {
            DecompileResults res = d.decompileFunction(f, 120, monitor);
            String c = res.decompileCompleted() ? res.getDecompiledFunction().getC() : "// failed: " + res.getErrorMessage();
            Files.writeString(new File(out, f.getEntryPoint() + "_" + f.getName() + ".c").toPath(), c);
        }
        println("functions: " + funcs.size());
    }
}
