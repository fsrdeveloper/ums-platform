package com.ums.team;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableAsync;
@SpringBootApplication @EnableAsync
public class TeamServiceApplication {
    public static void main(String[] args) { SpringApplication.run(TeamServiceApplication.class, args); }
}
