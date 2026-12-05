package com.marco.bankapp.auth.controller;

// ---------------------------------------------------------------------------
// IMPORTS
// ---------------------------------------------------------------------------

// Clases de nuestro proyecto que usa la prueba.
import com.marco.bankapp.auth.dto.request.RegisterRequest; // lo que el cliente manda
import com.marco.bankapp.auth.dto.response.RegisterResponse; // lo que el servicio devuelve
import com.marco.bankapp.auth.enums.Role;
import com.marco.bankapp.auth.enums.UserStatus;
import com.marco.bankapp.auth.service.AuthService; // el servicio que vamos a simular
import com.marco.bankapp.common.exception.ConflictException; // el error de "email repetido"
import com.marco.bankapp.config.security.SecurityConfig;

// JUnit: el framework que ejecuta las pruebas.
import org.junit.jupiter.api.Test;

// Spring: lo necesario para levantar la parte web y simular peticiones HTTP.
// En Spring Boot 4 WebMvcTest vive en el paquete "webmvc.test".
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Set;
import java.util.UUID;

// "import static" trae métodos sueltos para escribir when(...) en vez de Mockito.when(...).
// Mockito: crea objetos falsos (mocks) y decide qué hacen.
import static org.mockito.ArgumentMatchers.any; // "cualquier valor de este tipo"
import static org.mockito.Mockito.never; // "cero veces"
import static org.mockito.Mockito.verify; // "comprueba que se llamó (o no) a..."
import static org.mockito.Mockito.when; // "cuando llamen a..., haz..."
// MockMvc: construir la petición y revisar la respuesta.
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post; // petición POST
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath; // leer un campo del JSON
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status; // revisar el código HTTP

// ---------------------------------------------------------------------------
// CONFIGURACIÓN DE LA PRUEBA
// ---------------------------------------------------------------------------

// @WebMvcTest(AuthController.class)
//   Levanta SOLO la capa web de Spring para este controlador: el controlador,
//   la validación (@Valid), la conversión JSON y el GlobalExceptionHandler.
//   NO levanta la base de datos, ni repositorios, ni servicios reales.
//   Por eso es rápida y prueba únicamente el controlador.
//
//   También prepara MockMvc (el simulador de peticiones) para inyectarlo.
//
// @Import(SecurityConfig.class)
//   @WebMvcTest no carga nuestras clases @Configuration. Sin esto, Spring
//   usaría su seguridad por defecto (con CSRF) y todo POST daría 403.
//   Con esto la prueba usa NUESTRAS reglas reales, así también comprueba
//   que /api/auth/register es pública.
@WebMvcTest(AuthController.class)
@Import(SecurityConfig.class)
public class AuthControllerTest {

        // MockMvc simula peticiones HTTP sin encender un servidor real.
        // @Autowired: Spring lo crea y nos lo entrega listo para usar.
        @Autowired
        private MockMvc mockMvc;

        // @MockitoBean pone un AuthService FALSO dentro de Spring, y el controlador
        // lo recibe en lugar del real. Por defecto no hace nada (devuelve null);
        // en cada prueba decidimos con when(...) qué debe devolver o qué error lanzar.
        // Así probamos el controlador sin depender de la base de datos.
        // (En Spring Boot 3 esto se llamaba @MockBean; en Boot 4 es @MockitoBean.)
        @MockitoBean
        private AuthService authService;

        // El cuerpo JSON de una petición válida, reutilizado por varias pruebas.
        // Las triples comillas """ son un "text block" de Java 17: se escribe el JSON
        // tal cual, sin escapar las comillas. Los nombres deben coincidir con los
        // campos de RegisterRequest (firstName, lastName, email...).
        private static final String VALID_BODY = """
                        {
                          "firstName": "Marco",
                          "lastName": "Manrique",
                          "email": "marco@example.com",
                          "password": "Secreta123",
                          "phone": "7471234567",
                          "dateOfBirth": "2002-05-14"
                        }
                        """;

        // -----------------------------------------------------------------------
        // PRUEBA 1: registro correcto -> 201 Created
        // -----------------------------------------------------------------------
        // @Test marca el método como una prueba que JUnit debe ejecutar.
        // "throws Exception" porque mockMvc.perform(...) puede lanzar excepciones;
        // si alguna ocurre, la prueba falla (que es lo que queremos).
        @Test
        void register_shouldReturn201WhenRequestIsValid() throws Exception {

                // ARRANGE (preparar): armamos lo que devolverá el servicio falso.
                // Es lo que respondería el AuthService real si el registro sale bien.
                RegisterResponse response = RegisterResponse.builder()
                                .id(UUID.randomUUID())
                                .email("marco@example.com")
                                .roles(Set.of(Role.CLIENTE))
                                .status(UserStatus.ACTIVE)
                                .build();

                // Le decimos al mock: "cuando alguien llame a register(...) con
                // cualquier RegisterRequest, devuelve 'response'".
                // any(RegisterRequest.class) = no nos importa el objeto exacto,
                // porque Spring lo crea a partir del JSON y no tenemos esa instancia.
                when(authService.register(any(RegisterRequest.class)))
                                .thenReturn(response);

                // ACT (actuar): hacemos la petición HTTP simulada.
                mockMvc.perform(post("/api/auth/register") // POST a la ruta del controlador
                                .contentType(MediaType.APPLICATION_JSON) // encabezado Content-Type: application/json
                                .content(VALID_BODY)) // el cuerpo de la petición
                                // ASSERT (comprobar): cada andExpect revisa una parte de la respuesta.
                                // Si alguna no se cumple, la prueba falla y dice cuál.
                                .andExpect(status().isCreated()) // código HTTP 201
                                // jsonPath lee campos del JSON de respuesta:
                                // $ = la raíz del JSON
                                // $.data = el campo "data" (lo pone ApiResponse.success)
                                // $.data.email = el email dentro de data
                                // [0] = el primer elemento de una lista
                                .andExpect(jsonPath("$.data.email").value("marco@example.com"))
                                .andExpect(jsonPath("$.data.roles[0]").value("CLIENTE"))
                                .andExpect(jsonPath("$.data.status").value("ACTIVE"))
                                // exists(): solo comprueba que el campo está, sin mirar su valor
                                // (la hora cambia en cada ejecución, no podemos fijarla).
                                .andExpect(jsonPath("$.timestamp").exists());

        }

        // -----------------------------------------------------------------------
        // PRUEBA 2: email repetido -> 409 Conflict
        // -----------------------------------------------------------------------
        @Test
        void register_shouldReturn409WhenRequestIsValid() throws Exception {

                // ARRANGE: esta vez el servicio falso LANZA un error en lugar de
                // devolver algo, como haría el real si el email ya existe.
                // thenReturn(...) = devuelve un valor; thenThrow(...) = lanza una excepción.
                when(authService.register(any(RegisterRequest.class)))
                                .thenThrow(new ConflictException(
                                                "EMAIL_ALREADY_EXISTS",
                                                "Email is already registered"));

                // ACT: mandamos datos válidos (el JSON no tiene nada malo; lo que
                // falla es el servicio).
                // Camino del error: servicio lanza ConflictException -> el controlador
                // no lo atrapa -> GlobalExceptionHandler.handleConflict lo convierte
                // en una respuesta 409 con un ApiError.
                mockMvc.perform(post("/api/auth/register")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(VALID_BODY))
                                // ASSERT: los errores NO van dentro de "data"; ApiError tiene
                                // los campos en la raíz: status, code, message, path, timestamp.
                                .andExpect(status().isConflict()) // código HTTP 409
                                .andExpect(jsonPath("$.code").value("EMAIL_ALREADY_EXISTS"))
                                .andExpect(jsonPath("$.message").value("Email is already registered"));

        }

        // -----------------------------------------------------------------------
        // PRUEBA 3: datos inválidos -> 400 Bad Request
        // -----------------------------------------------------------------------
        @Test
        void register_shouldReturn400WhenRequestIsInvalid() throws Exception {
                // ARRANGE: un JSON con datos malos (email sin @, contraseña de 3 caracteres).
                // Fallan las reglas de RegisterRequest: @Email en email y
                // @Size(min = 8, max = 72) en password.
                // No hay when(...): el servicio nunca debe llegar a ejecutarse.
                String invalidBody = """
                                {
                                "firstName": "Marco",
                                "lastName": "Manrique",
                                "email": "esto-no-es-email",
                                "password": "123",
                                "phone": "7471234567",
                                "dateOfBirth": "2002-05-14"
                                }
                                """;

                // ACT + ASSERT
                // Camino del error: @Valid revisa el RegisterRequest -> encuentra datos
                // malos -> Spring lanza MethodArgumentNotValidException ANTES de entrar
                // al método register() -> GlobalExceptionHandler.handleValidation
                // responde 400 con code "VALIDATION_ERROR".
                mockMvc.perform(post("/api/auth/register")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(invalidBody))
                                .andExpect(status().isBadRequest()) // código HTTP 400
                                // No revisamos $.message: el handler solo devuelve el mensaje
                                // del PRIMER campo que falla, y Spring no garantiza si sale
                                // primero el email o la contraseña. Revisar el code es seguro.
                                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));

                // ASSERT extra: verify comprueba cómo se usó el mock.
                // never() = el método register() se llamó CERO veces.
                // Esto demuestra que los datos malos se frenan en el controlador
                // y nunca llegan a la lógica del banco.
                verify(authService, never()).register(any(RegisterRequest.class));
        }

}
