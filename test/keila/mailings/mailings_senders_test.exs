defmodule Keila.Mailings.SenderTest do
  use Keila.DataCase, async: true
  alias Keila.Mailings
  alias Mailings.Sender

  describe "Creating senders" do
    @describetag :mailings
    test "through the API" do
      group = insert!(:group)
      project = insert!(:project, group: group)

      {:ok, %Sender{}} = Mailings.create_sender(project.id, params(:mailings_sender))
    end

    test "fails when there is a callback error" do
      group = insert!(:group)
      project = insert!(:project, group: group)

      params =
        params(:mailings_sender)
        |> Map.put("config", %{type: "test", test_string: "callback-fail"})

      assert {:error, %Ecto.Changeset{}} = Mailings.create_sender(project.id, params)

      assert [] == Mailings.get_project_senders(project.id)
    end
  end

  describe "Deleting senders" do
    @describetag :mailings
    test "is idempotent" do
      group = insert!(:group)
      project = insert!(:project, group: group)
      sender = insert!(:mailings_sender, project: project)

      assert :ok == Mailings.delete_sender(sender.id)
      assert nil == Mailings.get_sender(sender.id)
      assert :ok == Mailings.delete_sender(sender.id)
    end

    test "fails when there is a callback error" do
      group = insert!(:group)
      project = insert!(:project, group: group)

      %{id: id} =
        insert!(:mailings_sender,
          project: project,
          config: %{type: "test", test_string: "callback-fail"}
        )

      sender = Mailings.get_sender(id)

      assert {:error, _} = Mailings.delete_sender(sender.id)
      assert sender == Mailings.get_sender(sender.id)
    end
  end

  describe "Update senders" do
    @describetag :mailings
    test "through the API" do
      group = insert!(:group)
      project = insert!(:project, group: group)
      sender = insert!(:mailings_sender, project: project)

      config_params = %{
        "id" => sender.config.id,
        "type" => "test",
        "test_string" => "callback-success"
      }

      params = %{"name" => "Updated name", "config" => config_params}
      assert {:ok, %{name: "Updated name"}} = Mailings.update_sender(sender.id, params)
    end

    test "fails when there is a callback error" do
      group = insert!(:group)
      project = insert!(:project, group: group)
      sender = insert!(:mailings_sender, project: project)

      config_params = %{
        "id" => sender.config.id,
        "type" => "test",
        "test_string" => "callback-fail"
      }

      params = %{"name" => "Updated name", "config" => config_params}
      assert {:error, _changeset} = Mailings.update_sender(sender.id, params)
    end
  end

  describe "Sender from_email verification" do
    @describetag :mailings
    test "send_sender_verification_email creates token and sends email" do
      group = insert!(:group)
      project = insert!(:project, group: group)
      sender = insert!(:mailings_sender, project: project)
      from_email = sender.from_email

      Keila.Mailings.send_sender_verification_email(sender.id)

      assert %{success: 1} = Oban.drain_queue(queue: :system_mailer)
      {:email, %{text_body: text_body}} = assert_email_sent()
      [_, token] = Regex.run(~r{verify-sender/([^\s]+)}, text_body)

      assert {:ok, %Sender{verified_from_email: ^from_email}} =
               Mailings.verify_sender_from_email(token)
    end

    test "verify_sender_from_email fails with invalid token" do
      assert :error == Mailings.verify_sender_from_email("invalid-token")
    end

    test "cancel_sender_from_email_verification deletes token and returns :ok" do
      group = insert!(:group)
      project = insert!(:project, group: group)
      sender = insert!(:mailings_sender, project: project)

      # Create a token
      Keila.Mailings.send_sender_verification_email(sender.id)
      assert %{success: 1} = Oban.drain_queue(queue: :system_mailer)
      {:email, %{text_body: text_body}} = assert_email_sent()
      [_, token] = Regex.run(~r{verify-sender/([^\s]+)}, text_body)

      # Cancel the token
      assert :ok == Mailings.cancel_sender_from_email_verification(token)

      # Verify token is deleted - verification should fail
      assert :error == Mailings.verify_sender_from_email(token)
    end

    test "cancel_sender_from_email_verification returns :ok for non-existent token" do
      assert :ok == Mailings.cancel_sender_from_email_verification("non-existent-token")
    end
  end

  describe "Testing smtp senders authorization method" do
    @describetag :mailings
    test "allows smtp_auth_method none without username/password" do
      group = insert!(:group)
      project = insert!(:project, group: group)

      params =
        params(:mailings_sender)
        |> update_in(["config"], fn config ->
          config
          |> Map.put(:smtp_auth_method, "none")
          |> Map.delete(:smtp_username)
          |> Map.delete(:smtp_password)
        end)

      {:ok, sender} = Mailings.create_sender(project.id, params)

      assert sender.config.smtp_auth_method == "none"
      assert sender.config.smtp_username == nil
      assert sender.config.smtp_password == nil
    end

    test "requires smtp username/password when smtp_auth_method is password" do
      group = insert!(:group)
      project = insert!(:project, group: group)

      params =
        params(:mailings_sender)
        |> update_in(["config"], fn config ->
          config
          |> Map.put(:smtp_auth_method, "password")
          |> Map.delete(:smtp_username)
          |> Map.delete(:smtp_password)
        end)

      assert {:error, changeset} = Mailings.create_sender(project.id, params)
      errors = errors_on(changeset)
      assert "can't be blank" in errors.config.smtp_username
      assert "can't be blank" in errors.config.smtp_password
    end
  end

  describe "Testing smtp senders TLS mode" do
    @describetag :mailings
    test "requires smtp_tls_mode" do
      group = insert!(:group)
      project = insert!(:project, group: group)

      params =
        params(:mailings_sender)
        |> update_in(["config"], &Map.delete(&1, :smtp_tls_mode))

      assert {:error, changeset} = Mailings.create_sender(project.id, params)
      assert "can't be blank" in errors_on(changeset).config.smtp_tls_mode
    end

    test "rejects unknown smtp_tls_mode" do
      group = insert!(:group)
      project = insert!(:project, group: group)

      params =
        params(:mailings_sender)
        |> update_in(["config"], &Map.put(&1, :smtp_tls_mode, "auto"))

      assert {:error, changeset} = Mailings.create_sender(project.id, params)
      assert "is invalid" in errors_on(changeset).config.smtp_tls_mode
    end
  end

  describe "Lettermint senders" do
    @describetag :mailings
    test "can be created with an API token" do
      group = insert!(:group)
      project = insert!(:project, group: group)

      params =
        params(:mailings_sender,
          config: %{"type" => "lettermint", "lettermint_api_token" => "lm-token"}
        )

      assert {:ok, %Sender{config: config}} = Mailings.create_sender(project.id, params)
      assert config.lettermint_api_token == "lm-token"

      assert Keila.Mailings.SenderAdapters.Lettermint.to_swoosh_config(%Sender{config: config}) ==
               [adapter: Swoosh.Adapters.Lettermint, api_token: "lm-token"]
    end

    test "require an API token" do
      group = insert!(:group)
      project = insert!(:project, group: group)
      params = params(:mailings_sender, config: %{"type" => "lettermint"})

      assert {:error, changeset} = Mailings.create_sender(project.id, params)
      assert "can't be blank" in errors_on(changeset).config.lettermint_api_token
    end
  end
end
