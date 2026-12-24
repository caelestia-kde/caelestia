use std::path::PathBuf;

use thiserror::Error;

#[derive(Debug, Error)]
pub enum RecoveryError {
    #[error("i/o error: {0}")]
    Io(#[from] std::io::Error),

    #[error("invalid json: {0}")]
    Json(#[from] serde_json::Error),

    #[error("{path} exceeds maximum size of {max_bytes} bytes")]
    TooLarge { path: String, max_bytes: u64 },

    #[error("unsafe runtime path {path}: {reason}")]
    UnsafePath { path: PathBuf, reason: &'static str },

    #[error("disallowed target: {0}")]
    DisallowedTarget(String),

    #[error("invalid identifier: {0}")]
    InvalidIdentifier(String),

    #[error("{program} timed out after {secs}s")]
    Timeout { program: String, secs: u64 },

    #[error("required program not found: {0}")]
    MissingProgram(String),

    #[error("{program} failed ({code}): {stderr}")]
    CommandFailed {
        program: String,
        code: i32,
        stderr: String,
    },

    #[error("{0}")]
    Message(String),
}
