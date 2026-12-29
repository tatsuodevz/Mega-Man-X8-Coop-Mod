// Decompile the functions containing the given addresses (creating a function at an
// address if analysis missed it).
//   analyzeHeadless <proj_dir> <proj> -process SLES_529.88 -noanalysis -readOnly \
//     -scriptPath tools/ghidra -postScript DecompileAt.java <out_dir> <hexaddr> [...]
// Writes <out_dir>/<entry>_<name>.c plus the containing function's entry in index.txt.
//@category MMX8

import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.Address;
import ghidra.program.model.listing.Function;

import java.io.File;
import java.io.PrintWriter;
import java.nio.file.Files;

public class DecompileAt extends GhidraScript {
    @Override
    protected void run() throws Exception {
        String[] args = getScriptArgs();
        File out = new File(args[0]);
        out.mkdirs();
        DecompInterface d = new DecompInterface();
        d.openProgram(currentProgram);
        try (PrintWriter idx = new PrintWriter(new File(out, "index.txt"))) {
            for (int i = 1; i < args.length; i++) {
                Address a = toAddr(Long.parseLong(args[i], 16));
                Function f = getFunctionContaining(a);
                if (f == null) {
                    idx.printf("%s -> no function%n", a);
                    continue;
                }
                idx.printf("%s -> %s @ %s%n", a, f.getName(), f.getEntryPoint());
                DecompileResults r = d.decompileFunction(f, 180, monitor);
                String c = r.decompileCompleted() ? r.getDecompiledFunction().getC()
                        : "// failed: " + r.getErrorMessage();
                Files.writeString(new File(out, f.getEntryPoint() + "_" + f.getName() + ".c").toPath(), c);
            }
        }
    }
}
