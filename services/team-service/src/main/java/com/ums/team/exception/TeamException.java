package com.ums.team.exception;
import lombok.Getter;
@Getter
public class TeamException extends RuntimeException {
    private final String code;
    public TeamException(String message, String code) { super(message); this.code=code; }
}
