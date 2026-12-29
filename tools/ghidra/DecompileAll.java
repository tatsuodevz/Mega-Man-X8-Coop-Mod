// Decompile every function once, in parallel, so later searches are plain text greps.
//   ... -postScript DecompileAll.java <out_dir> [threads]
// Writes <out_dir>/<first 5 hex digits of entry>.c, each holding that block's functions.
//@category MMX8

import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.Function;

import java.io.File;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;

public class DecompileAll extends GhidraScript {
    @Override
    protected void run() throws Exception {
        String[] args = getScriptArgs();
        File out = new File(args[0]);
        out.mkdirs();
        int threads = args.length > 1 ? Integer.parseInt(args[1]) : 3;
        List<Function> funcs = new ArrayList<>();
        for (Function f : currentProgram.getFunctionManager().getFunctions(true)) funcs.add(f);
        ConcurrentHashMap<Long, String> text = new ConcurrentHashMap<>();
        AtomicInteger next = new AtomicInteger(), failed = new AtomicInteger();
        List<Thread> pool = new ArrayList<>();
        for (int t = 0; t < threads; t++) {
            Thread th = new Thread(() -> {
                DecompInterface d = new DecompInterface();
                d.openProgram(currentProgram);
                int i;
                while ((i = next.getAndIncrement()) < funcs.size()) {
                    Function f = funcs.get(i);
                    long entry = f.getEntryPoint().getOffset();
                    DecompileResults r = d.decompileFunction(f, 60, monitor);
                    if (r.decompileCompleted()) {
                        text.put(entry, r.getDecompiledFunction().getC());
                    } else {
                        failed.incrementAndGet();
                        text.put(entry, "// FAILED " + f.getName() + ": " + r.getErrorMessage() + "\n");
                    }
                }
                d.dispose();
            });
            th.start();
            pool.add(th);
        }
        for (Thread th : pool) th.join();
        TreeMap<String, StringBuilder> files = new TreeMap<>();
        for (Map.Entry<Long, String> e : new TreeMap<>(text).entrySet()) {
            String key = String.format("%08x", e.getKey()).substring(0, 5);
            files.computeIfAbsent(key, k -> new StringBuilder())
                .append(String.format("//@ %08x%n", e.getKey())).append(e.getValue());
        }
        for (Map.Entry<String, StringBuilder> e : files.entrySet())
            Files.writeString(new File(out, e.getKey() + ".c").toPath(), e.getValue().toString());
        println("functions: " + funcs.size() + " written: " + text.size() + " failed: " + failed.get());
    }
}
