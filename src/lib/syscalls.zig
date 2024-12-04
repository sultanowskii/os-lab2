pub const SyscallError = error{
    Open,
    Close,
    Read,
    Write,
    LSeek,
    FTruncate,
};
