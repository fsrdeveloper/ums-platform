package com.ums.auth.exception;

import lombok.Getter;

@Getter
public class AuthException extends RuntimeException {
    private final String code;

    public AuthException(String message, String code) {
        super(message);
        this.code = code;
    }
}
