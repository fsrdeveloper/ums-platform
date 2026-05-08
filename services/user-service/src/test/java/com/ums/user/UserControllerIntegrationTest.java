package com.ums.user;

import com.ums.user.dto.request.CreateUserRequest;
import com.ums.user.dto.request.UpdateUserRequest;
import com.ums.user.dto.response.UserResponse;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.*;
import org.springframework.security.test.context.support.WithMockUser;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

class UserControllerIntegrationTest extends BaseIntegrationTest {

    @Autowired
    TestRestTemplate restTemplate;

    // Helper – creates a user with an admin token via mock auth
    private HttpHeaders adminHeaders() {
        HttpHeaders headers = new HttpHeaders();
        // In real tests, obtain a token from the Auth Service test instance
        // Here we use a pre-signed test token seeded with ADMIN role
        headers.setBearerAuth(TestTokenHelper.adminToken());
        return headers;
    }

    @Test
    void createUser_validRequest_returns201() {
        var request = new CreateUserRequest(
                "alice@example.com", "Alice", "Smith", "+1-555-0100");

        ResponseEntity<UserResponse> response = restTemplate.exchange(
                "/v1/users", HttpMethod.POST,
                new HttpEntity<>(request, adminHeaders()), UserResponse.class);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.CREATED);
        assertThat(response.getBody().email()).isEqualTo("alice@example.com");
        assertThat(response.getBody().id()).isNotNull();
        assertThat(response.getBody().roles()).anyMatch(r -> r.name().equals("MEMBER"));
    }

    @Test
    void createUser_duplicateEmail_returns409() {
        var request = new CreateUserRequest(
                "duplicate@example.com", "Bob", "Jones", null);

        restTemplate.exchange("/v1/users", HttpMethod.POST,
                new HttpEntity<>(request, adminHeaders()), UserResponse.class);

        ResponseEntity<Map> second = restTemplate.exchange(
                "/v1/users", HttpMethod.POST,
                new HttpEntity<>(request, adminHeaders()), Map.class);

        assertThat(second.getStatusCode()).isEqualTo(HttpStatus.CONFLICT);
    }

    @Test
    void getUser_exists_returns200() {
        var create = new CreateUserRequest("get.me@example.com", "Get", "Me", null);
        UserResponse created = restTemplate.exchange(
                "/v1/users", HttpMethod.POST,
                new HttpEntity<>(create, adminHeaders()), UserResponse.class).getBody();

        ResponseEntity<UserResponse> response = restTemplate.exchange(
                "/v1/users/" + created.id(), HttpMethod.GET,
                new HttpEntity<>(adminHeaders()), UserResponse.class);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(response.getBody().email()).isEqualTo("get.me@example.com");
    }

    @Test
    void getUser_notFound_returns404() {
        ResponseEntity<Map> response = restTemplate.exchange(
                "/v1/users/00000000-0000-0000-0000-000000000000", HttpMethod.GET,
                new HttpEntity<>(adminHeaders()), Map.class);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.NOT_FOUND);
    }

    @Test
    void updateUser_partialFields_updatesCorrectly() {
        var create = new CreateUserRequest("update.me@example.com", "Old", "Name", null);
        UserResponse created = restTemplate.exchange(
                "/v1/users", HttpMethod.POST,
                new HttpEntity<>(create, adminHeaders()), UserResponse.class).getBody();

        var update = new UpdateUserRequest("New", null, "+1-555-9999", null);
        ResponseEntity<UserResponse> response = restTemplate.exchange(
                "/v1/users/" + created.id(), HttpMethod.PATCH,
                new HttpEntity<>(update, adminHeaders()), UserResponse.class);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(response.getBody().firstName()).isEqualTo("New");
        assertThat(response.getBody().lastName()).isEqualTo("Name");   // unchanged
        assertThat(response.getBody().phone()).isEqualTo("+1-555-9999");
    }

    @Test
    void deleteUser_softDeletes_returns204() {
        var create = new CreateUserRequest("delete.me@example.com", "Delete", "Me", null);
        UserResponse created = restTemplate.exchange(
                "/v1/users", HttpMethod.POST,
                new HttpEntity<>(create, adminHeaders()), UserResponse.class).getBody();

        ResponseEntity<Void> del = restTemplate.exchange(
                "/v1/users/" + created.id(), HttpMethod.DELETE,
                new HttpEntity<>(adminHeaders()), Void.class);

        assertThat(del.getStatusCode()).isEqualTo(HttpStatus.NO_CONTENT);

        // Verify deleted user returns 404
        ResponseEntity<Map> get = restTemplate.exchange(
                "/v1/users/" + created.id(), HttpMethod.GET,
                new HttpEntity<>(adminHeaders()), Map.class);
        assertThat(get.getStatusCode()).isEqualTo(HttpStatus.NOT_FOUND);
    }

    @Test
    void listUsers_withSearch_returnsMatchingUsers() {
        restTemplate.exchange("/v1/users", HttpMethod.POST,
                new HttpEntity<>(new CreateUserRequest("search1@example.com", "Unique", "Person", null),
                        adminHeaders()), UserResponse.class);

        ResponseEntity<Map> response = restTemplate.exchange(
                "/v1/users?query=Unique", HttpMethod.GET,
                new HttpEntity<>(adminHeaders()), Map.class);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
    }

    @Test
    void assignRole_validRole_updatesUserRoles() {
        var create = new CreateUserRequest("role.test@example.com", "Role", "Test", null);
        UserResponse created = restTemplate.exchange(
                "/v1/users", HttpMethod.POST,
                new HttpEntity<>(create, adminHeaders()), UserResponse.class).getBody();

        ResponseEntity<Map> response = restTemplate.exchange(
                "/v1/users/" + created.id() + "/roles", HttpMethod.POST,
                new HttpEntity<>(Map.of("role", "ADMIN"), adminHeaders()), Map.class);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
    }

    @Test
    void suspendUser_activatesAfter_statusChanges() {
        var create = new CreateUserRequest("suspend.me@example.com", "Suspend", "Me", null);
        UserResponse created = restTemplate.exchange(
                "/v1/users", HttpMethod.POST,
                new HttpEntity<>(create, adminHeaders()), UserResponse.class).getBody();

        restTemplate.exchange("/v1/users/" + created.id() + "/suspend",
                HttpMethod.POST, new HttpEntity<>(adminHeaders()), Void.class);

        UserResponse suspended = restTemplate.exchange(
                "/v1/users/" + created.id(), HttpMethod.GET,
                new HttpEntity<>(adminHeaders()), UserResponse.class).getBody();
        assertThat(suspended.status()).isEqualTo("SUSPENDED");

        restTemplate.exchange("/v1/users/" + created.id() + "/activate",
                HttpMethod.POST, new HttpEntity<>(adminHeaders()), Void.class);

        UserResponse activated = restTemplate.exchange(
                "/v1/users/" + created.id(), HttpMethod.GET,
                new HttpEntity<>(adminHeaders()), UserResponse.class).getBody();
        assertThat(activated.status()).isEqualTo("ACTIVE");
    }
}
