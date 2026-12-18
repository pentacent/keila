defmodule Keila.Mailings.SenderCreationDisabledTest do
  use Keila.DataCase, async: false
  alias Keila.Mailings

  setup do
    Application.put_env(:keila, :sender_creation_disabled, true)

    on_exit(fn ->
      Application.put_env(:keila, :sender_creation_disabled, false)
    end)

    group = insert!(:group)
    project = insert!(:project, group: group)

    %{project: project}
  end

  @tag :mailings
  test "senders not using a shared sender can't be created", %{project: project} do
    assert {:error, changeset} = Mailings.create_sender(project.id, params(:mailings_sender))
    assert "sender creation is disabled" in errors_on(changeset).config
    assert [] == Mailings.get_project_senders(project.id)
  end

  @tag :mailings
  test "shared senders can't be changed into other senders", %{project: project} do
    shared_sender = insert!(:mailings_shared_sender)

    sender =
      insert!(:mailings_sender,
        project: project,
        shared_sender: shared_sender,
        config: %{type: "shared_ses"}
      )

    config_params = %{
      "id" => sender.config.id,
      "type" => "smtp",
      "smtp_relay" => "mail.example.com",
      "smtp_tls_mode" => "starttls",
      "smtp_username" => "foo",
      "smtp_password" => "BatteryHorseStaple"
    }

    params = %{"shared_sender_id" => nil, "config" => config_params}

    assert {:error, changeset} = Mailings.update_sender(sender.id, params)
    assert "sender creation is disabled" in errors_on(changeset).config

    assert %{shared_sender_id: shared_sender_id, config: %{type: "shared_ses"}} =
             Mailings.get_sender(sender.id)

    assert shared_sender_id == shared_sender.id
  end

  @tag :mailings
  test "senders can be changed to use a shared sender", %{project: project} do
    shared_sender = insert!(:mailings_shared_sender)
    sender = insert!(:mailings_sender, project: project)

    params = %{
      "shared_sender_id" => shared_sender.id,
      "config" => %{"id" => sender.config.id, "type" => "shared_ses"}
    }

    assert {:ok, %{config: %{type: "shared_ses"}}} = Mailings.update_sender(sender.id, params)
  end

  @tag :mailings
  test "existing senders can still be updated", %{project: project} do
    sender = insert!(:mailings_sender, project: project)

    assert {:ok, %{name: "Updated name"}} =
             Mailings.update_sender(sender.id, %{"name" => "Updated name"})
  end
end
