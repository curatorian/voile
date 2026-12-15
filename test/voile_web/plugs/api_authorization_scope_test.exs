defmodule VoileWeb.Plugs.APIAuthorizationScopeTest do
  @moduledoc """
  Regression tests for the SEC-01 fix: API token scopes were defined in the
  schema but never enforced by the router — a read-only token could create,
  update, and delete collections/items/fines and even mint new (more
  privileged) tokens.

  Scope inference (see `APIAuthorization.infer_required_scope/1`):
    * GET/HEAD → `read`, POST/PUT/PATCH → `write`, DELETE → `delete`
    * `/api/v1/tokens` → `admin` (token management)
    * `/api/v1/users` → `users:read` / `users:write` (member PII)
  """
  use VoileWeb.ConnCase, async: true

  import Voile.AccountsFixtures

  alias Voile.Schema.System

  describe "REST method-to-scope mapping" do
    setup do
      user = user_fixture()

      {:ok, _token, read_token} =
        System.create_api_token(user, %{"name" => "read-only", "scopes" => ["read"]})

      {:ok, _token, write_token} =
        System.create_api_token(user, %{"name" => "writer", "scopes" => ["read", "write"]})

      {:ok, _token, full_token} =
        System.create_api_token(user, %{
          "name" => "full",
          "scopes" => ["read", "write", "delete", "admin"]
        })

      %{user: user, read_token: read_token, write_token: write_token, full_token: full_token}
    end

    test "a read-only token may GET collections", %{conn: conn, read_token: token} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> get(~p"/api/v1/collections")

      assert conn.status == 200
    end

    test "a read-only token cannot POST collections", %{conn: conn, read_token: token} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/v1/collections", %{"collection" => %{"title" => "nope"}})

      assert conn.status == 403
    end

    test "a write token can create a collection through the router", %{
      conn: conn,
      write_token: token
    } do
      creator = Voile.MasterFixtures.creator_fixture()
      resource_class = Voile.MetadataFixtures.resource_class_fixture()
      node = Voile.SystemFixtures.node_fixture()

      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/v1/collections", %{
          "collection" => %{
            "collection_code" => "API-#{Ecto.UUID.generate()}",
            "title" => "Scoped Write Test",
            "description" => "created via write-scoped API token",
            "status" => "draft",
            "access_level" => "public",
            "thumbnail" => "some-thumbnail",
            "creator_id" => creator.id,
            "type_id" => resource_class.id,
            "unit_id" => node.id
          }
        })

      assert conn.status == 201
    end

    test "a users:write-only token cannot GET /users (read requires users:read)", %{
      conn: conn
    } do
      user = user_fixture()

      {:ok, _token, users_write_token} =
        System.create_api_token(user, %{"name" => "users-writer", "scopes" => ["users:write"]})

      conn =
        conn
        |> put_req_header("authorization", "Bearer #{users_write_token}")
        |> get(~p"/api/v1/users")

      assert conn.status == 403
    end

    test "a write token cannot DELETE collections", %{conn: conn, write_token: token} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> delete(~p"/api/v1/collections/#{Ecto.UUID.generate()}")

      assert conn.status == 403
    end

    test "a token holding admin scope passes every method", %{
      conn: conn,
      full_token: token
    } do
      get_conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> get(~p"/api/v1/collections")

      delete_conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> delete(~p"/api/v1/collections/#{Ecto.UUID.generate()}")

      assert get_conn.status == 200
      # Non-existent collection id → 404 from the controller, which proves the
      # scope check passed (a scope denial would be 403 before dispatch).
      assert delete_conn.status == 404
    end
  end

  describe "token management requires the admin scope" do
    setup do
      user = user_fixture()

      {:ok, _token, read_token} =
        System.create_api_token(user, %{"name" => "read-only", "scopes" => ["read"]})

      {:ok, _token, admin_token} =
        System.create_api_token(user, %{"name" => "admin", "scopes" => ["admin"]})

      %{read_token: read_token, admin_token: admin_token}
    end

    test "a read-only token cannot list tokens", %{conn: conn, read_token: token} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> get(~p"/api/v1/tokens")

      assert conn.status == 403
    end

    test "a read-only token cannot mint a new (write-scoped) token", %{
      conn: conn,
      read_token: token
    } do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/v1/tokens", %{
          "token" => %{"name" => "escalated", "scopes" => ["admin"]}
        })

      assert conn.status == 403
    end

    test "an admin-scoped token can reach token creation", %{conn: conn, admin_token: token} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/v1/tokens", %{
          "token" => %{"name" => "secondary", "scopes" => ["read"]}
        })

      refute conn.status == 403
    end
  end

  describe "user PII requires the dedicated users:read scope" do
    setup do
      user = user_fixture()

      {:ok, _token, read_token} =
        System.create_api_token(user, %{"name" => "read-only", "scopes" => ["read"]})

      {:ok, _token, users_read_token} =
        System.create_api_token(user, %{"name" => "users-reader", "scopes" => ["users:read"]})

      %{read_token: read_token, users_read_token: users_read_token}
    end

    test "a generic read-only token cannot list users (PII)", %{
      conn: conn,
      read_token: token
    } do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> get(~p"/api/v1/users")

      assert conn.status == 403
    end

    test "a users:read token can list users", %{conn: conn, users_read_token: token} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> get(~p"/api/v1/users")

      assert conn.status == 200
    end
  end

  describe "user PII redaction (SEC-06)" do
    setup do
      identifier = 12_000_000_000 + :erlang.unique_integer([:positive])

      user =
        user_fixture(%{
          "identifier" => Integer.to_string(identifier),
          "address" => "Jl. Kenangan No. 1",
          "phone_number" => "+62-812-1"
        })

      {:ok, _token, users_read_token} =
        System.create_api_token(user, %{"name" => "users-reader", "scopes" => ["users:read"]})

      {:ok, _token, admin_token} =
        System.create_api_token(user, %{"name" => "admin", "scopes" => ["admin"]})

      %{
        user: user,
        identifier: identifier,
        users_read_token: users_read_token,
        admin_token: admin_token
      }
    end

    test "users:read tokens get a redacted profile (no contact/birth/IP/suspension detail)", %{
      conn: conn,
      identifier: identifier,
      users_read_token: token
    } do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> get(~p"/api/v1/users/#{identifier}")

      assert conn.status == 200
      %{"data" => data} = json_response(conn, 200)

      refute Map.has_key?(data, "email")
      refute Map.has_key?(data, "address")
      refute Map.has_key?(data, "phone_number")
      refute Map.has_key?(data, "birth_date")
      refute Map.has_key?(data, "birth_place")
      refute Map.has_key?(data, "last_login_ip")
      refute Map.has_key?(data, "suspension_reason")

      assert data["manually_suspended"] == false
    end

    test "admin-scoped tokens get the full profile", %{
      conn: conn,
      identifier: identifier,
      admin_token: token
    } do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> get(~p"/api/v1/users/#{identifier}")

      assert conn.status == 200
      %{"data" => data} = json_response(conn, 200)

      assert data["email"] != nil
      assert data["address"] == "Jl. Kenangan No. 1"
      assert data["phone_number"] == "+62-812-1"
    end
  end
end
