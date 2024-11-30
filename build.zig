const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const lib = b.addSharedLibrary(.{
        .name = "dio",
        .root_source_file = b.path("src/lib/dio.zig"),
        .target = target,
        .optimize = optimize,
    });
    lib.linkLibC();
    b.installArtifact(lib);

    const exe = b.addExecutable(.{
        .name = "os-lab2",
        .root_source_file = b.path("src/exe/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    exe.linkLibC();

    // schizophrenia
    // thanks to https://ziggit.dev/t/what-happened-to-addmodule/2908/3
    exe.root_module.addImport("dio", b.createModule(.{
        .root_source_file = b.path("src/lib/dio.zig"),
    }));

    b.installArtifact(exe);

    const playground = b.addExecutable(.{
        .name = "playground",
        .root_source_file = b.path("src/playground/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    playground.linkLibC();
    b.installArtifact(playground);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());

    // This allows the user to pass arguments to the application in the build
    // command itself, like this: `zig build run -- arg1 arg2 etc`
    if (b.args) |args| {
        run_cmd.addArgs(args);
    }

    const run_step = b.step("run", "Run the app");
    run_step.dependOn(&run_cmd.step);

    // Tests
    const test_step = b.step("test", "Run all tests");

    const tests = b.addTest(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    tests.linkLibC();
    const run_tests = b.addRunArtifact(tests);
    test_step.dependOn(&run_tests.step);
}
